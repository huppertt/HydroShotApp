import Foundation
import SwiftData
import MuseKit
import MendiSereniBrainKit

enum CaptureDevice: String, CaseIterable, Identifiable, Codable {
    case mendiNIRS
    case mendiSereniBrain
    case muse

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mendiNIRS: "Mendi NIRS"
        case .mendiSereniBrain: "Mendi-SereniBrain"
        case .muse: "Muse NIRS + EEG"
        }
    }

    var subtitle: String {
        switch self {
        case .mendiNIRS: "NIRS"
        case .mendiSereniBrain, .muse: "NIRS + EEG"
        }
    }

    var includesEEG: Bool { self != .mendiNIRS }
    var usesMuseKit: Bool { self == .muse }
}

@Model
final class ParticipantProfile {
    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.createdAt = .now
    }
}

@Model
final class ParticipantSession {
    @Attribute(.unique) var id: UUID
    var profileID: UUID
    var startedAt: Date

    init(id: UUID = UUID(), profileID: UUID, startedAt: Date = .now) {
        self.id = id
        self.profileID = profileID
        self.startedAt = startedAt
    }
}

@Model
final class HydroShotDrinkLog {
    @Attribute(.unique) var id: UUID
    var profileID: UUID
    var loggedAt: Date

    init(id: UUID = UUID(), profileID: UUID, loggedAt: Date) {
        self.id = id
        self.profileID = profileID
        self.loggedAt = loggedAt
    }
}

@Model
final class RecordingSession {
    @Attribute(.unique) var id: UUID
    var profileID: UUID
    var participantSessionID: UUID?
    var deviceRawValue: String
    var startedAt: Date
    var durationSeconds: Double
    var qualityPassed: Bool
    var qualityWarning: String
    var nirsFilePath: String?
    var eegFilePath: String?
    var summaryMetricsJSON: String?
    var summaryError: String?
    var cognitiveTaskJSON: String?
    var nBackTaskJSON: String?
    var memoryTaskJSON: String?
    var trailMakingTaskJSON: String?

    init(
        id: UUID = UUID(),
        profileID: UUID,
        participantSessionID: UUID? = nil,
        device: CaptureDevice,
        startedAt: Date,
        durationSeconds: Double,
        qualityPassed: Bool,
        qualityWarning: String,
        nirsFilePath: String? = nil,
        eegFilePath: String? = nil,
        summaryMetricsJSON: String? = nil,
        summaryError: String? = nil,
        cognitiveTaskJSON: String? = nil,
        nBackTaskJSON: String? = nil,
        memoryTaskJSON: String? = nil,
        trailMakingTaskJSON: String? = nil
    ) {
        self.id = id
        self.profileID = profileID
        self.participantSessionID = participantSessionID
        self.deviceRawValue = device.rawValue
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.qualityPassed = qualityPassed
        self.qualityWarning = qualityWarning
        self.nirsFilePath = nirsFilePath
        self.eegFilePath = eegFilePath
        self.summaryMetricsJSON = summaryMetricsJSON
        self.summaryError = summaryError
        self.cognitiveTaskJSON = cognitiveTaskJSON
        self.nBackTaskJSON = nBackTaskJSON
        self.memoryTaskJSON = memoryTaskJSON
        self.trailMakingTaskJSON = trailMakingTaskJSON
    }

    var device: CaptureDevice {
        CaptureDevice(rawValue: deviceRawValue) ?? .mendiNIRS
    }

    @MainActor var summaryMetrics: SessionSummaryMetrics? {
        guard let summaryMetricsJSON,
              let data = summaryMetricsJSON.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(SessionSummaryMetrics.self, from: data)
    }

    @MainActor var cognitiveTask: CognitiveTaskPerformance? {
        guard let cognitiveTaskJSON,
              let data = cognitiveTaskJSON.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(CognitiveTaskPerformance.self, from: data)
    }

    @MainActor var nBackTask: NBackTaskPerformance? {
        guard let nBackTaskJSON,
              let data = nBackTaskJSON.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(NBackTaskPerformance.self, from: data)
    }

    @MainActor var memoryTask: MemoryTaskPerformance? {
        guard let memoryTaskJSON,
              let data = memoryTaskJSON.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(MemoryTaskPerformance.self, from: data)
    }

    @MainActor var trailMakingTask: TrailMakingTaskPerformance? {
        guard let trailMakingTaskJSON,
              let data = trailMakingTaskJSON.data(using: .utf8)
        else { return nil }
        return try? JSONDecoder().decode(TrailMakingTaskPerformance.self, from: data)
    }
}

enum DeviceRuntime {
    static let muse = MuseManager()
}
