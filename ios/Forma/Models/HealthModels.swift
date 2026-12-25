import Foundation
import SwiftData

// MARK: - Allenamenti importati da Apple Salute

@Model
final class HealthWorkout {
    /// UUID univoco dell'allenamento in HealthKit: evita duplicazioni.
    @Attribute(.unique) var healthKitUUID: String = ""
    var activityTypeRaw: Int = 0
    var activityName: String = ""
    var symbolName: String = "figure.mixed.cardio"
    var startDate: Date = Date()
    var endDate: Date = Date()
    var durationSeconds: Double = 0
    var activeEnergyKcal: Double? = nil
    var distanceMeters: Double? = nil
    var distanceTypeName: String? = nil
    var averageHeartRate: Double? = nil
    var maxHeartRate: Double? = nil
    var sourceName: String = ""
    var sourceBundleID: String = ""
    var deviceName: String? = nil
    var importedAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \HeartRateSample.workout)
    var heartRateSamples: [HeartRateSample] = []

    init(
        healthKitUUID: String,
        activityTypeRaw: Int,
        activityName: String,
        symbolName: String,
        startDate: Date,
        endDate: Date,
        durationSeconds: Double,
        activeEnergyKcal: Double? = nil,
        distanceMeters: Double? = nil,
        distanceTypeName: String? = nil,
        averageHeartRate: Double? = nil,
        maxHeartRate: Double? = nil,
        sourceName: String = "",
        sourceBundleID: String = "",
        deviceName: String? = nil,
        importedAt: Date = Date()
    ) {
        self.healthKitUUID = healthKitUUID
        self.activityTypeRaw = activityTypeRaw
        self.activityName = activityName
        self.symbolName = symbolName
        self.startDate = startDate
        self.endDate = endDate
        self.durationSeconds = durationSeconds
        self.activeEnergyKcal = activeEnergyKcal
        self.distanceMeters = distanceMeters
        self.distanceTypeName = distanceTypeName
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.sourceName = sourceName
        self.sourceBundleID = sourceBundleID
        self.deviceName = deviceName
        self.importedAt = importedAt
    }

    var sortedHeartRateSamples: [HeartRateSample] {
        heartRateSamples.sorted {
            if $0.timestamp == $1.timestamp {
                return $0.id.uuidString < $1.id.uuidString
            }
            return $0.timestamp < $1.timestamp
        }
    }

    var hasDistance: Bool { distanceMeters != nil }
    var hasHeartRate: Bool { averageHeartRate != nil || maxHeartRate != nil || !heartRateSamples.isEmpty }
}

@Model
final class HeartRateSample {
    var id: UUID = UUID()
    var timestamp: Date = Date()
    var bpm: Double = 0
    var workout: HealthWorkout? = nil

    init(id: UUID = UUID(), timestamp: Date, bpm: Double) {
        self.id = id
        self.timestamp = timestamp
        self.bpm = bpm
    }
}

// MARK: - Dati trasferibili dal lettore HealthKit

struct HeartRatePoint: Equatable, Sendable {
    let timestamp: Date
    let bpm: Double
}

struct ImportedWorkout: Sendable {
    let healthKitUUID: String
    let activityTypeRaw: Int
    let activityName: String
    let symbolName: String
    let startDate: Date
    let endDate: Date
    let durationSeconds: Double
    let activeEnergyKcal: Double?
    let distanceMeters: Double?
    let distanceTypeName: String?
    let averageHeartRate: Double?
    let maxHeartRate: Double?
    let sourceName: String
    let sourceBundleID: String
    let deviceName: String?
    let heartRateSamples: [HeartRatePoint]
}

struct HealthChangeBatch: Sendable {
    let imported: [ImportedWorkout]
    let deletedUUIDs: [String]
    let newAnchorData: Data?
}

enum HealthSyncError: LocalizedError, Sendable {
    case unavailable
    case queryFailed(String)
    case authorizationFailed(String)
    case invalidAnchor

    var errorDescription: String? {
        switch self {
        case .unavailable:
            "Apple Salute non è disponibile su questo dispositivo."
        case .queryFailed(let message):
            "Impossibile leggere i dati da Apple Salute: \(message)"
        case .authorizationFailed(let message):
            "Richiesta di accesso ad Apple Salute non riuscita: \(message)"
        case .invalidAnchor:
            "Sincronizzazione non valida. Riprova a sincronizzare."
        }
    }
}
