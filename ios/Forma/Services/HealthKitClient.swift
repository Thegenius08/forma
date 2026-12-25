@preconcurrency import HealthKit
import Foundation

/// Livello di accesso a HealthKit. Tutte le letture vengono convertite in valori
/// `Sendable` prima di tornare al livello applicativo.
final class HealthKitClient: @unchecked Sendable {
    private let store = HKHealthStore()

    private struct WorkoutBox: @unchecked Sendable {
        let value: HKWorkout
    }

    private struct AnchoredRawBatch: @unchecked Sendable {
        let workouts: [WorkoutBox]
        let deletedUUIDs: [String]
        let newAnchorData: Data?
    }

    // MARK: Autorizzazione

    static var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    private static var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [HKObjectType.workoutType()]
        var quantityIdentifiers: [HKQuantityTypeIdentifier] = [
            .heartRate,
            .activeEnergyBurned,
            .distanceWalkingRunning,
            .distanceCycling,
            .distanceSwimming,
            .distanceWheelchair,
            .distanceDownhillSnowSports
        ]
        if #available(iOS 18.0, *) {
            quantityIdentifiers.append(contentsOf: [
                .distanceRowing,
                .distancePaddleSports,
                .distanceCrossCountrySkiing,
                .distanceSkatingSports
            ])
        }
        for identifier in quantityIdentifiers {
            if let type = HKObjectType.quantityType(forIdentifier: identifier) {
                types.insert(type)
            }
        }
        return types
    }

    func requestAuthorization() async throws {
        guard Self.isAvailable else { throw HealthSyncError.unavailable }
        let types = Self.readTypes
        let shareTypes = Set<HKSampleType>()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.requestAuthorization(toShare: shareTypes, read: types) { success, error in
                if let error {
                    continuation.resume(throwing: HealthSyncError.authorizationFailed(error.localizedDescription))
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: HealthSyncError.authorizationFailed("richiesta non completata"))
                }
            }
        }
    }

    /// Indica se HealthKit ritiene che la richiesta di autorizzazione debba ancora essere presentata.
    func isRequestNeeded() async -> Bool {
        guard Self.isAvailable else { return false }
        let types = Self.readTypes
        let shareTypes = Set<HKSampleType>()
        return await withCheckedContinuation { continuation in
            store.getRequestStatusForAuthorization(toShare: shareTypes, read: types) { status, _ in
                continuation.resume(returning: status == .shouldRequest)
            }
        }
    }

    // MARK: Sincronizzazione incrementale

    /// Legge le modifiche ai workout tramite query ancorata: nuovi allenamenti,
    /// aggiornamenti e eliminazioni esplicite da HealthKit.
    func fetchChanges(anchorData: Data?) async throws -> HealthChangeBatch {
        guard Self.isAvailable else { throw HealthSyncError.unavailable }
        let anchor = Self.decodeAnchor(from: anchorData)
        let raw = try await fetchAnchoredWorkouts(anchor: anchor)

        var imported: [ImportedWorkout] = []
        imported.reserveCapacity(raw.workouts.count)
        for box in raw.workouts {
            let item = try await details(for: box)
            imported.append(item)
        }
        return HealthChangeBatch(
            imported: imported,
            deletedUUIDs: raw.deletedUUIDs,
            newAnchorData: raw.newAnchorData
        )
    }

    private func fetchAnchoredWorkouts(anchor: HKQueryAnchor?) async throws -> AnchoredRawBatch {
        let workoutType = HKObjectType.workoutType()
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKAnchoredObjectQuery(
                type: workoutType,
                predicate: nil,
                anchor: anchor,
                limit: HKObjectQueryNoLimit
            ) { _, samples, deletedObjects, newAnchor, error in
                if let error {
                    continuation.resume(throwing: HealthSyncError.queryFailed(error.localizedDescription))
                    return
                }
                let workouts = (samples ?? []).compactMap { $0 as? HKWorkout }.map(WorkoutBox.init)
                let deleted = (deletedObjects ?? []).map { $0.uuid.uuidString }
                let anchorData = newAnchor.flatMap { Self.encodeAnchor($0) }
                continuation.resume(returning: AnchoredRawBatch(workouts: workouts, deletedUUIDs: deleted, newAnchorData: anchorData))
            }
            store.execute(query)
        }
    }

    // MARK: Dettaglio allenamento

    private func details(for box: WorkoutBox) async throws -> ImportedWorkout {
        let workout = box.value
        let heartRates = await fetchHeartRateSamples(from: workout.startDate, to: workout.endDate)

        var activeEnergy: Double?
        if let energyType = Self.quantityType(.activeEnergyBurned),
           let energy = workout.statistics(for: energyType)?.sumQuantity() {
            activeEnergy = energy.doubleValue(for: .kilocalorie())
        }

        var distanceMeters: Double?
        var distanceName: String?
        if let info = Self.distanceInfo(for: workout.workoutActivityType),
           let quantity = workout.statistics(for: info.type)?.sumQuantity() {
            distanceMeters = quantity.doubleValue(for: .meter())
            distanceName = info.label
        }

        let averageHeartRate: Double?
        let maxHeartRate: Double?
        if heartRates.isEmpty {
            averageHeartRate = nil
            maxHeartRate = nil
        } else {
            let values = heartRates.map(\.bpm)
            averageHeartRate = values.reduce(0, +) / Double(values.count)
            maxHeartRate = values.max()
        }

        let activity = Self.activityInfo(for: workout.workoutActivityType)
        let source = workout.sourceRevision.source
        let deviceName = workout.device?.name?.trimmingCharacters(in: .whitespacesAndNewlines)

        return ImportedWorkout(
            healthKitUUID: workout.uuid.uuidString,
            activityTypeRaw: Int(workout.workoutActivityType.rawValue),
            activityName: activity.name,
            symbolName: activity.symbol,
            startDate: workout.startDate,
            endDate: workout.endDate,
            durationSeconds: max(0, workout.duration),
            activeEnergyKcal: activeEnergy,
            distanceMeters: distanceMeters,
            distanceTypeName: distanceName,
            averageHeartRate: averageHeartRate,
            maxHeartRate: maxHeartRate,
            sourceName: source.name,
            sourceBundleID: source.bundleIdentifier,
            deviceName: (deviceName?.isEmpty ?? true) ? nil : deviceName,
            heartRateSamples: heartRates
        )
    }

    private func fetchHeartRateSamples(from start: Date, to end: Date) async -> [HeartRatePoint] {
        guard let heartRateType = Self.quantityType(.heartRate) else { return [] }
        let predicate = HKQuery.predicateForSamples(
            withStart: start,
            end: end,
            options: [.strictStartDate, .strictEndDate]
        )
        let sortDescriptors = [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: heartRateType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: sortDescriptors
            ) { _, samples, _ in
                let unit = HKUnit.count().unitDivided(by: .minute())
                let points: [HeartRatePoint] = (samples ?? []).compactMap { $0 as? HKQuantitySample }.map { sample in
                    HeartRatePoint(
                        timestamp: sample.startDate,
                        bpm: sample.quantity.doubleValue(for: unit)
                    )
                }
                continuation.resume(returning: points)
            }
            store.execute(query)
        }
    }

    // MARK: Ancoraggio

    private static func encodeAnchor(_ anchor: HKQueryAnchor) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
    }

    private static func decodeAnchor(from data: Data?) -> HKQueryAnchor? {
        guard let data else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    }

    // MARK: Tipi HealthKit

    private static func quantityType(_ identifier: HKQuantityTypeIdentifier) -> HKQuantityType? {
        HKObjectType.quantityType(forIdentifier: identifier)
    }

    private static func distanceInfo(for activity: HKWorkoutActivityType) -> (type: HKQuantityType, label: String)? {
        switch activity {
        case .walking, .running, .hiking:
            return quantityInfo(.distanceWalkingRunning, label: "Cammino e corsa")
        case .cycling, .handCycling:
            return quantityInfo(.distanceCycling, label: "Ciclismo")
        case .swimming:
            return quantityInfo(.distanceSwimming, label: "Nuoto")
        case .wheelchairWalkPace, .wheelchairRunPace:
            return quantityInfo(.distanceWheelchair, label: "Sedia a rotelle")
        case .downhillSkiing, .snowboarding, .snowSports:
            return quantityInfo(.distanceDownhillSnowSports, label: "Sport sulla neve")
        case .rowing:
            if #available(iOS 18.0, *) {
                return quantityInfo(.distanceRowing, label: "Canottaggio")
            }
            return nil
        case .paddleSports:
            if #available(iOS 18.0, *) {
                return quantityInfo(.distancePaddleSports, label: "Pagaia")
            }
            return nil
        case .crossCountrySkiing:
            if #available(iOS 18.0, *) {
                return quantityInfo(.distanceCrossCountrySkiing, label: "Sci di fondo")
            }
            return nil
        case .skatingSports:
            if #available(iOS 18.0, *) {
                return quantityInfo(.distanceSkatingSports, label: "Pattinaggio")
            }
            return nil
        default:
            return nil
        }
    }

    private static func quantityInfo(_ identifier: HKQuantityTypeIdentifier, label: String) -> (type: HKQuantityType, label: String)? {
        guard let type = quantityType(identifier) else { return nil }
        return (type, label)
    }

    private static func activityInfo(for type: HKWorkoutActivityType) -> (name: String, symbol: String) {
        switch type {
        case .traditionalStrengthTraining: ("Allenamento con i pesi", "dumbbell.fill")
        case .functionalStrengthTraining: ("Allenamento funzionale", "figure.strengthtraining.functional")
        case .highIntensityIntervalTraining: ("HIIT", "figure.highintensity.intervaltraining")
        case .crossTraining: ("Cross training", "figure.cross.training")
        case .mixedCardio: ("Cardio misto", "figure.mixed.cardio")
        case .elliptical: ("Ellittica", "figure.elliptical")
        case .rowing: ("Canottaggio", "figure.rower")
        case .stairClimbing, .stairs: ("Salita di scale", "figure.stairs")
        case .stepTraining: ("Step", "figure.step.training")
        case .coreTraining: ("Core training", "figure.core.training")
        case .flexibility: ("Mobilità", "figure.flexibility")
        case .preparationAndRecovery: ("Recupero e defaticamento", "figure.cooldown")
        case .mindAndBody: ("Mente e corpo", "figure.mind.and.body")
        case .yoga: ("Yoga", "figure.yoga")
        case .pilates: ("Pilates", "figure.pilates")
        case .running: ("Corsa", "figure.run")
        case .walking: ("Camminata", "figure.walk")
        case .hiking: ("Escursionismo", "figure.hiking")
        case .cycling: ("Ciclismo", "figure.outdoor.cycle")
        case .handCycling: ("Handbike", "figure.hand.cycling")
        case .swimming: ("Nuoto", "figure.pool.swim")
        case .waterFitness: ("Ginnastica in acqua", "figure.water.fitness")
        case .waterPolo: ("Pallanuoto", "figure.waterpolo")
        case .waterSports: ("Sport acquatici", "drop.fill")
        case .sailing: ("Vela", "sailboat.fill")
        case .surfingSports: ("Surf", "figure.surfing")
        case .paddleSports: ("Sport con pagaia", "figure.rower")
        case .dance: ("Danza", "figure.dance")
        case .cardioDance: ("Danza aerobica", "figure.dance")
        case .socialDance: ("Ballo", "figure.dance")
        case .barre: ("Barre", "figure.flexibility")
        case .pickleball: ("Pickleball", "figure.tennis")
        case .fitnessGaming: ("Fitness gaming", "gamecontroller.fill")
        case .cooldown: ("Defaticamento", "figure.cooldown")
        case .swimBikeRun: ("Triathlon", "figure.pool.swim")
        case .boxing: ("Boxe", "figure.boxing")
        case .kickboxing: ("Kickboxing", "figure.kickboxing")
        case .martialArts: ("Arti marziali", "figure.martial.arts")
        case .wrestling: ("Lotta", "figure.wrestling")
        case .fencing: ("Scherma", "figure.fencing")
        case .archery: ("Tiro con l'arco", "figure.archery")
        case .bowling: ("Bowling", "figure.bowling")
        case .golf: ("Golf", "figure.golf")
        case .tennis: ("Tennis", "figure.tennis")
        case .tableTennis: ("Tennistavolo", "figure.table.tennis")
        case .badminton: ("Badminton", "figure.badminton")
        case .squash: ("Squash", "figure.squash")
        case .racquetball: ("Racquetball", "figure.racquetball")
        case .soccer: ("Calcio", "figure.soccer")
        case .basketball: ("Basket", "figure.basketball")
        case .volleyball: ("Pallavolo", "figure.volleyball")
        case .baseball: ("Baseball", "figure.baseball")
        case .softball: ("Softball", "figure.softball")
        case .americanFootball: ("Football americano", "figure.american.football")
        case .australianFootball: ("Football australiano", "figure.australian.football")
        case .rugby: ("Rugby", "figure.rugby")
        case .handball: ("Pallamano", "figure.handball")
        case .hockey: ("Hockey", "figure.hockey")
        case .lacrosse: ("Lacrosse", "figure.lacrosse")
        case .cricket: ("Cricket", "figure.cricket")
        case .climbing: ("Arrampicata", "figure.climbing")
        case .equestrianSports: ("Equitazione", "figure.equestrian.sports")
        case .fishing: ("Pesca", "figure.fishing")
        case .hunting: ("Caccia", "figure.hunting")
        case .jumpRope: ("Corda", "figure.jumprope")
        case .gymnastics: ("Ginnastica", "figure.gymnastics")
        case .trackAndField: ("Atletica", "figure.track.and.field")
        case .skatingSports: ("Pattinaggio", "figure.skating")
        case .snowSports: ("Sport sulla neve", "figure.snowboarding")
        case .downhillSkiing: ("Sci alpino", "figure.skiing.downhill")
        case .snowboarding: ("Snowboard", "figure.snowboarding")
        case .crossCountrySkiing: ("Sci di fondo", "figure.cross.country.skiing")
        case .curling: ("Curling", "figure.curling")
        case .play: ("Gioco", "figure.play")
        case .other: ("Altro allenamento", "figure.mixed.cardio")
        default: ("Allenamento", "figure.mixed.cardio")
        }
    }
}
