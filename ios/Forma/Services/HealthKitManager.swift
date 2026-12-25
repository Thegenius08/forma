import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class HealthKitManager {
    private(set) var isAvailable: Bool
    private(set) var hasRequestedAuthorization: Bool
    private(set) var needsAuthorizationRequest: Bool
    private(set) var isSyncing: Bool = false
    private(set) var syncPhase: String? = nil
    private(set) var lastSyncDate: Date?
    var lastError: String? = nil

    @ObservationIgnored private let client = HealthKitClient()

    init() {
        isAvailable = HealthKitClient.isAvailable
        let defaults = UserDefaults.standard
        let requested = defaults.bool(forKey: DefaultsKey.healthRequested)
        hasRequestedAuthorization = requested
        needsAuthorizationRequest = !requested
        lastSyncDate = defaults.object(forKey: DefaultsKey.healthLastSync) as? Date
    }

    /// Aggiorna lo stato della richiesta di autorizzazione senza presentare alcun popup.
    func refreshAuthorizationStatus() async {
        guard isAvailable else {
            needsAuthorizationRequest = false
            return
        }
        let needed = await client.isRequestNeeded()
        needsAuthorizationRequest = needed
        if !needed && !hasRequestedAuthorization {
            hasRequestedAuthorization = true
            UserDefaults.standard.set(true, forKey: DefaultsKey.healthRequested)
        }
    }

    /// Presenta la richiesta di sola lettura e, se completata, avvia la sincronizzazione.
    func connectAndSync(context: ModelContext) async {
        guard isAvailable else {
            lastError = HealthSyncError.unavailable.errorDescription
            return
        }
        guard !isSyncing else { return }
        lastError = nil
        do {
            try await client.requestAuthorization()
        } catch {
            lastError = error.localizedDescription
            return
        }
        hasRequestedAuthorization = true
        needsAuthorizationRequest = false
        UserDefaults.standard.set(true, forKey: DefaultsKey.healthRequested)
        // Una nuova richiesta può concedere tipi prima non accessibili:
        // ripartiamo dall'inizio per leggere tutto lo storico disponibile.
        UserDefaults.standard.removeObject(forKey: DefaultsKey.healthAnchor)
        await sync(context: context)
    }

    /// Rilegge tutto lo storico disponibile da Apple Salute senza creare duplicati.
    /// Utile dopo aver modificato i permessi di lettura nelle Impostazioni di iOS.
    func reloadHistory(context: ModelContext) async {
        guard isAvailable, !isSyncing else { return }
        UserDefaults.standard.removeObject(forKey: DefaultsKey.healthAnchor)
        await sync(context: context)
    }

    /// Sincronizza nuovi allenamenti, aggiornamenti ed eliminazioni da HealthKit.
    func sync(context: ModelContext) async {
        guard isAvailable else {
            lastError = HealthSyncError.unavailable.errorDescription
            return
        }
        guard !isSyncing else { return }

        isSyncing = true
        syncPhase = "Lettura degli allenamenti da Apple Salute…"
        lastError = nil
        defer {
            isSyncing = false
            syncPhase = nil
        }

        let defaults = UserDefaults.standard
        do {
            let anchor = defaults.data(forKey: DefaultsKey.healthAnchor)
            let batch = try await client.fetchChanges(anchorData: anchor)

            syncPhase = "Aggiornamento dello storico locale…"
            try apply(batch: batch, context: context)

            if let newAnchor = batch.newAnchorData {
                defaults.set(newAnchor, forKey: DefaultsKey.healthAnchor)
            }
            let now = Date()
            defaults.set(now, forKey: DefaultsKey.healthLastSync)
            lastSyncDate = now
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Da chiamare dopo eliminazione di tutti i dati o importazione di un backup.
    func resetLocalState() {
        let defaults = UserDefaults.standard
        hasRequestedAuthorization = defaults.bool(forKey: DefaultsKey.healthRequested)
        lastSyncDate = defaults.object(forKey: DefaultsKey.healthLastSync) as? Date
        needsAuthorizationRequest = !hasRequestedAuthorization
        lastError = nil
    }

    // MARK: Applicazione delle modifiche al database locale

    private func apply(batch: HealthChangeBatch, context: ModelContext) throws {
        do {
            let stored = try context.fetch(FetchDescriptor<HealthWorkout>())
            var byUUID: [String: HealthWorkout] = [:]
            for workout in stored {
                byUUID[workout.healthKitUUID] = workout
            }

            // Eliminazioni esplicite comunicate da HealthKit.
            for uuid in batch.deletedUUIDs {
                if let workout = byUUID.removeValue(forKey: uuid) {
                    context.delete(workout)
                }
            }

            // Inserimenti e aggiornamenti, senza duplicati grazie all'UUID HealthKit.
            for item in batch.imported {
                if let existing = byUUID[item.healthKitUUID] {
                    update(existing, with: item, context: context)
                } else {
                    let workout = makeWorkout(from: item)
                    context.insert(workout)
                    byUUID[item.healthKitUUID] = workout
                }
            }
            try context.save()
        } catch {
            context.rollback()
            throw HealthSyncError.queryFailed("salvataggio dei dati importati non riuscito (\(error.localizedDescription))")
        }
    }

    private func makeWorkout(from item: ImportedWorkout) -> HealthWorkout {
        let workout = HealthWorkout(
            healthKitUUID: item.healthKitUUID,
            activityTypeRaw: item.activityTypeRaw,
            activityName: item.activityName,
            symbolName: item.symbolName,
            startDate: item.startDate,
            endDate: item.endDate,
            durationSeconds: item.durationSeconds,
            activeEnergyKcal: item.activeEnergyKcal,
            distanceMeters: item.distanceMeters,
            distanceTypeName: item.distanceTypeName,
            averageHeartRate: item.averageHeartRate,
            maxHeartRate: item.maxHeartRate,
            sourceName: item.sourceName,
            sourceBundleID: item.sourceBundleID,
            deviceName: item.deviceName,
            importedAt: Date()
        )
        for point in item.heartRateSamples {
            workout.heartRateSamples.append(HeartRateSample(timestamp: point.timestamp, bpm: point.bpm))
        }
        return workout
    }

    private func update(_ workout: HealthWorkout, with item: ImportedWorkout, context: ModelContext) {
        workout.activityTypeRaw = item.activityTypeRaw
        workout.activityName = item.activityName
        workout.symbolName = item.symbolName
        workout.startDate = item.startDate
        workout.endDate = item.endDate
        workout.durationSeconds = item.durationSeconds
        workout.activeEnergyKcal = item.activeEnergyKcal
        workout.distanceMeters = item.distanceMeters
        workout.distanceTypeName = item.distanceTypeName
        workout.averageHeartRate = item.averageHeartRate
        workout.maxHeartRate = item.maxHeartRate
        workout.sourceName = item.sourceName
        workout.sourceBundleID = item.sourceBundleID
        workout.deviceName = item.deviceName
        workout.importedAt = Date()

        let oldSamples = workout.heartRateSamples
        workout.heartRateSamples.removeAll()
        for old in oldSamples {
            context.delete(old)
        }
        for point in item.heartRateSamples {
            workout.heartRateSamples.append(HeartRateSample(timestamp: point.timestamp, bpm: point.bpm))
        }
    }
}
