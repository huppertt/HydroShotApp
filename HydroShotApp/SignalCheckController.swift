import Combine
import Foundation
import MuseKit
import MendiSereniBrainKit
import SwiftData

struct SignalCheckResult {
    let passed: Bool
    let summary: String
    let channels: [(name: String, result: String, passed: Bool)]
}

@MainActor
final class SignalCheckController: ObservableObject {
    @Published private(set) var isChecking = false
    @Published private(set) var secondsRemaining = 0
    @Published private(set) var result: SignalCheckResult?
    @Published private(set) var connectionError: String?

    static let duration: TimeInterval = 10
    private var countdownTimer: Timer?
    private var samplePollTimer: Timer?
    private var sampleTimes: [Double] = []
    private var lastSampleIndex = -1
    private var device: CaptureDevice?

    func start(device: CaptureDevice) {
        guard !isChecking else { return }
        self.device = device
        result = nil
        connectionError = nil
        secondsRemaining = Int(Self.duration)

        if device.usesMuseKit {
            let muse = DeviceRuntime.muse
            guard muse.connectedDeviceName != nil else {
                connectionError = "Connect a Muse headset before checking signal quality."
                return
            }
            isChecking = true
            countdownTimer?.invalidate()
            countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.secondsRemaining -= 1
                    if self.secondsRemaining <= 0 {
                        self.countdownTimer?.invalidate()
                        self.countdownTimer = nil
                    }
                }
            }
            muse.runSignalCheck(duration: Self.duration) { [weak self] passed in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.countdownTimer?.invalidate()
                    self.countdownTimer = nil
                    self.isChecking = false
                    self.secondsRemaining = 0
                    let report = muse.lastSignalQualityReport
                    var channels = (report?.fnirs?.channels ?? []).map { channel in
                        (channel.channel.displayName, String(describing: channel.level), channel.isGood)
                    }
                    if let eeg = report?.eeg, !eeg.isPlaceholder {
                        channels.append(contentsOf: eeg.electrodes.map { electrode in
                            (
                                "EEG \(electrode.electrode.displayName)",
                                String(format: "%.0f µV · %@", electrode.stdMicrovolts, String(describing: electrode.level)),
                                electrode.isGood
                            )
                        })
                    }
                    let summary = report.map { $0.passed
                        ? "The Muse signal quality check passed."
                        : "One or more Muse sensors need adjustment."
                    } ?? "The Muse signal quality check did not return a complete report."
                    self.result = SignalCheckResult(passed: passed, summary: summary, channels: channels)
                }
            }
            return
        }

        guard MendiManager.shared.isConnected else {
            connectionError = "Connect the Mendi NIRS device before checking signal quality."
            return
        }
        if device.includesEEG && !EEGManager.shared.isConnected {
            connectionError = "Connect the SereniBrain EEG device before checking signal quality."
            return
        }

        sampleTimes = []
        lastSampleIndex = -1
        isChecking = true
        MendiManager.shared.startCollection()
        if device.includesEEG {
            EEGManager.shared.startCollection()
        }

        samplePollTimer?.invalidate()
        samplePollTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.pollMendiSamples() }
        }
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.secondsRemaining -= 1
                if self.secondsRemaining <= 0 {
                    self.countdownTimer?.invalidate()
                    self.countdownTimer = nil
                    self.finishMendiCheck()
                }
            }
        }
    }

    func cancel() {
        countdownTimer?.invalidate()
        samplePollTimer?.invalidate()
        countdownTimer = nil
        samplePollTimer = nil
        if isChecking, let device, !device.usesMuseKit {
            MendiManager.shared.stopCollection()
            if device.includesEEG { EEGManager.shared.stopCollection() }
        } else if isChecking {
            DeviceRuntime.muse.disconnect()
        }
        isChecking = false
    }

    private func pollMendiSamples() {
        let sampleCount = MendiManager.shared.data[0].count
        guard sampleCount - 1 > lastSampleIndex else { return }
        let now = Date.timeIntervalSinceReferenceDate
        for _ in (lastSampleIndex + 1)..<sampleCount {
            sampleTimes.append(now)
        }
        lastSampleIndex = sampleCount - 1
    }

    private func finishMendiCheck() {
        samplePollTimer?.invalidate()
        samplePollTimer = nil
        let mendi = MendiManager.shared
        let device = device ?? .mendiNIRS
        mendi.stopCollection()
        if device.includesEEG { EEGManager.shared.stopCollection() }

        guard let first = sampleTimes.first, let last = sampleTimes.last, last > first else {
            result = SignalCheckResult(
                passed: false,
                summary: "No usable NIRS samples were received. Check the device connection and try again.",
                channels: []
            )
            isChecking = false
            return
        }

        let rate = Double(sampleTimes.count - 1) / (last - first)
        let corrected = [
            NIRSQualityEstimator.ChannelSamples(channel: .leftLong, wavelength1: mendi.data[0], wavelength2: mendi.data[1]),
            NIRSQualityEstimator.ChannelSamples(channel: .rightLong, wavelength1: mendi.data[2], wavelength2: mendi.data[3]),
            NIRSQualityEstimator.ChannelSamples(channel: .short, wavelength1: mendi.data[4], wavelength2: mendi.data[5]),
        ]
        let raw = [
            NIRSQualityEstimator.ChannelSamples(channel: .leftLong, wavelength1: mendi.rawUncorrected[0], wavelength2: mendi.rawUncorrected[1]),
            NIRSQualityEstimator.ChannelSamples(channel: .rightLong, wavelength1: mendi.rawUncorrected[2], wavelength2: mendi.rawUncorrected[3]),
            NIRSQualityEstimator.ChannelSamples(channel: .short, wavelength1: mendi.rawUncorrected[4], wavelength2: mendi.rawUncorrected[5]),
        ]

        guard let report = NIRSQualityEstimator.evaluate(fs: rate, channels: corrected, ambientChannels: raw) else {
            result = SignalCheckResult(
                passed: false,
                summary: "There was not enough signal to evaluate sensor contact. Adjust the headset and try again.",
                channels: []
            )
            isChecking = false
            return
        }

        if let means = Self.baseline(mendi) {
            mendi.setSessionBaseline(
                left660: means[0], left805: means[1],
                right660: means[2], right805: means[3],
                ss660: means[4], ss805: means[5]
            )
        }

        let lightWarning = report.ambient?.isContaminated == true
        var channels = report.channels.map {
            ($0.channel.displayName, String(format: "%.1f dB", $0.cardiacSNRdB), $0.isGood)
        }
        if device.includesEEG,
           let eegReport = EEGQualityEstimator.evaluate(samples: EEGManager.shared.eegdata),
           let channel = eegReport.channel {
            channels.append((
                "SereniBrain EEG",
                String(format: "%.0f raw units · %@", channel.stdRawUnits, String(describing: channel.level)),
                channel.isGood
            ))
        }
        let passed = report.allGood && !(report.ambient?.isContaminated ?? false)
        let summary = lightWarning
            ? "Room-light flicker is affecting the signal. Dim the lights and check again."
            : passed
                ? "NIRS contact looks good. You can continue."
                : "Reposition the headset so the sensors sit flat against the scalp."

        result = SignalCheckResult(passed: passed, summary: summary, channels: channels)
        isChecking = false
    }

    private static func baseline(_ manager: MendiManager) -> [Double]? {
        let values = (0..<6).map { index -> Double? in
            let samples = manager.data[index]
            guard !samples.isEmpty else { return nil }
            return samples.reduce(0, +) / Double(samples.count)
        }
        guard values.allSatisfy({ $0 != nil }) else { return nil }
        return values.compactMap { $0 }
    }
}

@MainActor
final class QuickSessionController: ObservableObject {
    static let duration = 120

    @Published private(set) var isRunning = false
    @Published private(set) var secondsRemaining = duration
    @Published private(set) var errorMessage: String?
    @Published private(set) var savedSessionID: UUID?
    @Published private(set) var startedAt: Date?

    private var timer: Timer?
    private var sessionID = UUID()
    private var participantSessionID: UUID?
    private var device: CaptureDevice?
    private var profileID: UUID?
    private var profileName = ""
    private var qualityPassed = false
    private var qualityWarning = ""
    private var modelContext: ModelContext?
    private var hasFinished = false
    private var museRecordingURL: URL?
    private var cognitiveTask: CognitiveTaskPerformance?
    private var nBackTask: NBackTaskPerformance?
    private var memoryTask: MemoryTaskPerformance?
    private var trailMakingTask: TrailMakingTaskPerformance?

    func start(
        device: CaptureDevice,
        profileID: UUID,
        participantSessionID: UUID,
        profileName: String,
        qualityPassed: Bool,
        qualityWarning: String,
        modelContext: ModelContext,
        duration: Int = 120,
        taskName: String = "quick-session"
    ) {
        guard !isRunning else { return }
        self.device = device
        self.profileID = profileID
        self.participantSessionID = participantSessionID
        self.profileName = profileName
        self.qualityPassed = qualityPassed
        self.qualityWarning = qualityWarning
        self.modelContext = modelContext
        cognitiveTask = nil
        nBackTask = nil
        memoryTask = nil
        trailMakingTask = nil
        self.startedAt = .now
        self.sessionID = UUID()
        self.hasFinished = false
        self.savedSessionID = nil
        self.museRecordingURL = nil
        self.secondsRemaining = duration
        self.errorMessage = nil

        if device.usesMuseKit {
            let configuration = MuseTaskConfiguration(
                record: .allEnabled,
                enableRealtimeProcessing: false,
                enableNeuroFeedback: false,
                expectedEvents: []
            )
            guard let recordingURL = DeviceRuntime.muse.startRecording(
                taskName: "\(taskName)-\(sessionID.uuidString)",
                configuration: configuration
            ) else {
                errorMessage = "MuseKit could not start a recording. Confirm the Muse headset is connected."
                return
            }
            museRecordingURL = recordingURL
            DeviceRuntime.muse.recordEvent(
                label: "quick_session_start",
                type: .startAcquisition
            )
        } else {
            guard MendiManager.shared.isConnected else {
                errorMessage = "The Mendi NIRS device is disconnected."
                return
            }
            if device.includesEEG && !EEGManager.shared.isConnected {
                errorMessage = "The SereniBrain EEG device is disconnected."
                return
            }
            MendiManager.shared.startCollection()
            if device.includesEEG { EEGManager.shared.startCollection() }
        }

        isRunning = true
        timer?.invalidate()
        if duration > 0 {
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.secondsRemaining -= 1
                    if self.secondsRemaining <= 0 {
                        self.timer?.invalidate()
                        self.timer = nil
                        self.finish()
                    }
                }
            }
        }
    }

    func stopEarly() {
        guard isRunning else { return }
        finish()
    }

    func stopWithCognitiveTask(_ performance: CognitiveTaskPerformance) {
        guard isRunning else { return }
        cognitiveTask = performance
        finish()
    }

    func stopWithNBackTask(_ performance: NBackTaskPerformance) {
        guard isRunning else { return }
        nBackTask = performance
        finish()
    }

    func stopWithMemoryTask(_ performance: MemoryTaskPerformance) {
        guard isRunning else { return }
        memoryTask = performance
        finish()
    }

    func stopWithTrailMakingTask(_ performance: TrailMakingTaskPerformance) {
        guard isRunning else { return }
        trailMakingTask = performance
        finish()
    }

    func stopIfNeeded(cognitiveTask performance: CognitiveTaskPerformance?) {
        if isRunning {
            cognitiveTask = performance
            finish()
        }
    }

    func stopIfNeeded() {
        stopIfNeeded(cognitiveTask: nil)
    }

    private func finish() {
        guard !hasFinished,
              let device,
              let profileID,
              let participantSessionID,
              let modelContext else { return }
        hasFinished = true
        timer?.invalidate()
        timer = nil
        isRunning = false

        let completedAt = Date()
        let actualDuration = startedAt.map { completedAt.timeIntervalSince($0) } ?? 0
        var nirsPath: String?
        var eegPath: String?
        var summaryMetricsJSON: String?
        var summaryError: String?
        do {
            if device.usesMuseKit {
                DeviceRuntime.muse.stopRecording()
                guard let recordingURL = DeviceRuntime.muse.lastRecordingURL ?? museRecordingURL else {
                    throw NSError(
                        domain: "HydroShotRecording",
                        code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "MuseKit did not provide a recording location."]
                    )
                }
                let fileURL = try Self.writeMuseJSON(
                    sourceDirectory: recordingURL,
                    profileID: profileID,
                    participantSessionID: participantSessionID,
                    profileName: profileName,
                    sessionID: sessionID,
                    device: device,
                    startedAt: startedAt ?? completedAt,
                    completedAt: completedAt,
                    duration: actualDuration,
                    qualityPassed: qualityPassed,
                    qualityWarning: qualityWarning
                )
                nirsPath = fileURL.path
                if device.includesEEG { eegPath = fileURL.path }
                do {
                    try FileManager.default.removeItem(at: recordingURL)
                } catch {
                    summaryError = "The JSON recording was saved, but temporary Muse CSV files could not be removed: \(error.localizedDescription)"
                }
            } else {
                MendiManager.shared.stopCollection()
                if device.includesEEG { EEGManager.shared.stopCollection() }
                let fileURL = try Self.writeMendiJSON(
                    profileID: profileID,
                    participantSessionID: participantSessionID,
                    profileName: profileName,
                    sessionID: sessionID,
                    device: device,
                    startedAt: startedAt ?? completedAt,
                    completedAt: completedAt,
                    duration: actualDuration,
                    qualityPassed: qualityPassed,
                    qualityWarning: qualityWarning
                )
                nirsPath = fileURL.path
                if device.includesEEG { eegPath = fileURL.path }
            }

            if let nirsPath, let cognitiveTask {
                let recordingURL = URL(fileURLWithPath: nirsPath)
                var recording = try RecordingDataFile.read(from: recordingURL)
                recording.cognitiveTask = cognitiveTask
                try recording.write(to: recordingURL)
            }
            if let nirsPath, let nBackTask {
                let recordingURL = URL(fileURLWithPath: nirsPath)
                var recording = try RecordingDataFile.read(from: recordingURL)
                recording.nBackTask = nBackTask
                try recording.write(to: recordingURL)
            }
            if let nirsPath, let memoryTask {
                let recordingURL = URL(fileURLWithPath: nirsPath)
                var recording = try RecordingDataFile.read(from: recordingURL)
                recording.memoryTask = memoryTask
                try recording.write(to: recordingURL)
            }
            if let nirsPath, let trailMakingTask {
                let recordingURL = URL(fileURLWithPath: nirsPath)
                var recording = try RecordingDataFile.read(from: recordingURL)
                recording.trailMakingTask = trailMakingTask
                try recording.write(to: recordingURL)
            }

            if let nirsPath {
                do {
                    let metrics = try SessionSummaryAnalyzer.analyze(
                        device: device,
                        nirsURL: URL(fileURLWithPath: nirsPath),
                        eegURL: eegPath.map { URL(fileURLWithPath: $0) },
                        duration: actualDuration
                    )
                    let encoded = try JSONEncoder().encode(metrics)
                    guard let json = String(data: encoded, encoding: .utf8) else {
                        throw NSError(
                            domain: "HydroShotRecording",
                            code: 3,
                            userInfo: [NSLocalizedDescriptionKey: "The calculated session summary could not be encoded."]
                        )
                    }
                    summaryMetricsJSON = json
                    var recording = try RecordingDataFile.read(from: URL(fileURLWithPath: nirsPath))
                    recording.summaryMetrics = metrics
                    recording.summaryError = summaryError
                    try recording.write(to: URL(fileURLWithPath: nirsPath))
                } catch {
                    summaryError = [summaryError, error.localizedDescription]
                        .compactMap { $0 }
                        .joined(separator: " ")
                    do {
                        var recording = try RecordingDataFile.read(from: URL(fileURLWithPath: nirsPath))
                        recording.summaryError = summaryError
                        try recording.write(to: URL(fileURLWithPath: nirsPath))
                    } catch {
                        summaryError = (summaryError ?? "")
                            + " The raw JSON recording was saved, but summary status could not be added: \(error.localizedDescription)"
                    }
                }
            }

            let record = RecordingSession(
                id: sessionID,
                profileID: profileID,
                participantSessionID: participantSessionID,
                device: device,
                startedAt: startedAt ?? .now,
                durationSeconds: actualDuration,
                qualityPassed: qualityPassed,
                qualityWarning: qualityWarning,
                nirsFilePath: nirsPath,
                eegFilePath: eegPath,
                summaryMetricsJSON: summaryMetricsJSON,
                summaryError: summaryError,
                cognitiveTaskJSON: try cognitiveTask.map { performance in
                    let encoded = try JSONEncoder().encode(performance)
                    guard let json = String(data: encoded, encoding: .utf8) else {
                        throw NSError(
                            domain: "HydroShotRecording",
                            code: 8,
                            userInfo: [NSLocalizedDescriptionKey: "The cognitive task results could not be encoded."]
                        )
                    }
                    return json
                },
                nBackTaskJSON: try nBackTask.map { performance in
                    let encoded = try JSONEncoder().encode(performance)
                    guard let json = String(data: encoded, encoding: .utf8) else {
                        throw NSError(
                            domain: "HydroShotRecording",
                            code: 9,
                            userInfo: [NSLocalizedDescriptionKey: "The N-back task results could not be encoded."]
                        )
                    }
                    return json
                },
                memoryTaskJSON: try memoryTask.map { performance in
                    let encoded = try JSONEncoder().encode(performance)
                    guard let json = String(data: encoded, encoding: .utf8) else {
                        throw NSError(
                            domain: "HydroShotRecording",
                            code: 10,
                            userInfo: [NSLocalizedDescriptionKey: "The Memory task results could not be encoded."]
                        )
                    }
                    return json
                },
                trailMakingTaskJSON: try trailMakingTask.map { performance in
                    let encoded = try JSONEncoder().encode(performance)
                    guard let json = String(data: encoded, encoding: .utf8) else {
                        throw NSError(
                            domain: "HydroShotRecording",
                            code: 11,
                            userInfo: [NSLocalizedDescriptionKey: "The Trails task results could not be encoded."]
                        )
                    }
                    return json
                }
            )
            modelContext.insert(record)
            try modelContext.save()
            savedSessionID = sessionID
        } catch {
            errorMessage = "The recording ended, but saving it failed: \(error.localizedDescription)"
        }
    }

    private static func writeMendiJSON(
        profileID: UUID,
        participantSessionID: UUID,
        profileName: String,
        sessionID: UUID,
        device: CaptureDevice,
        startedAt: Date,
        completedAt: Date,
        duration: TimeInterval,
        qualityPassed: Bool,
        qualityWarning: String
    ) throws -> URL {
        let mendi = MendiManager.shared
        guard let sampleCount = mendi.data.first?.count, sampleCount > 0 else {
            throw NSError(
                domain: "HydroShotRecording",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "No NIRS samples were received."]
            )
        }
        let headers = [
            "uncorrected_660_left", "uncorrected_805_left", "uncorrected_660_right",
            "uncorrected_805_right", "uncorrected_660_short", "uncorrected_805_short",
            "ambient_left", "ambient_right", "ambient_short",
            "corrected_660_left", "corrected_805_left", "corrected_660_right",
            "corrected_805_right", "corrected_660_short", "corrected_805_short",
            "hbo_left", "hbr_left", "hbo_right", "hbr_right", "hbo_short", "hbr_short",
            "event_marker",
        ]
        let sourceColumns = mendi.rawUncorrected + mendi.ambient + Array(mendi.data.prefix(13))
        let count = min(sampleCount, sourceColumns.prefix(headers.count).map(\.count).min() ?? 0)
        guard count > 0 else {
            throw NSError(
                domain: "HydroShotRecording",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: "The Mendi data channels did not contain aligned samples."]
            )
        }
        let sampleRate = 31.2
        let nirs = RecordingSignalData(
            sampleRateHz: sampleRate,
            timeSeconds: (0..<count).map { Double($0) / sampleRate },
            columns: Dictionary(uniqueKeysWithValues: zip(headers, sourceColumns).map {
                ($0.0, Array($0.1.prefix(count)))
            })
        )
        let eeg: RecordingSignalData?
        if device.includesEEG {
            let values = EEGManager.shared.eegdata
            let eegSampleRate = 250.12
            eeg = values.isEmpty ? nil : RecordingSignalData(
                sampleRateHz: eegSampleRate,
                timeSeconds: (0..<values.count).map { Double($0) / eegSampleRate },
                columns: ["value": values]
            )
        } else {
            eeg = nil
        }
        let recording = RecordingDataFile(
            sessionID: sessionID,
            profileID: profileID,
            participantSessionID: participantSessionID,
            profileName: profileName,
            device: device,
            startedAt: startedAt,
            completedAt: completedAt,
            durationSeconds: duration,
            qualityPassed: qualityPassed,
            qualityWarning: qualityWarning,
            nirs: nirs,
            eeg: eeg
        )
        return try saveRecordingFile(
            recording,
            profileID: profileID,
            participantSessionID: participantSessionID,
            scanID: sessionID
        )
    }

    private static func writeMuseJSON(
        sourceDirectory: URL,
        profileID: UUID,
        participantSessionID: UUID,
        profileName: String,
        sessionID: UUID,
        device: CaptureDevice,
        startedAt: Date,
        completedAt: Date,
        duration: TimeInterval,
        qualityPassed: Bool,
        qualityWarning: String
    ) throws -> URL {
        let opticsURL = sourceDirectory.appendingPathComponent("optics.csv")
        let optics = try readCSV(at: opticsURL)
        guard let times = optics.columns["time"], !times.isEmpty else {
            throw NSError(
                domain: "HydroShotRecording",
                code: 5,
                userInfo: [NSLocalizedDescriptionKey: "MuseKit did not record any timestamped optics samples."]
            )
        }
        var nirsColumns = optics.columns
        nirsColumns.removeValue(forKey: "time")
        let nirs = RecordingSignalData(
            sampleRateHz: samplingRate(times),
            timeSeconds: times,
            columns: nirsColumns
        )

        let eegURL = sourceDirectory.appendingPathComponent("eeg.csv")
        let eeg: RecordingSignalData?
        if FileManager.default.fileExists(atPath: eegURL.path) {
            let table = try readCSV(at: eegURL)
            if let eegTimes = table.columns["time"], !eegTimes.isEmpty {
                var eegColumns = table.columns
                eegColumns.removeValue(forKey: "time")
                eeg = RecordingSignalData(
                    sampleRateHz: samplingRate(eegTimes),
                    timeSeconds: eegTimes,
                    columns: eegColumns
                )
            } else {
                eeg = nil
            }
        } else {
            eeg = nil
        }

        let recording = RecordingDataFile(
            sessionID: sessionID,
            profileID: profileID,
            participantSessionID: participantSessionID,
            profileName: profileName,
            device: device,
            startedAt: startedAt,
            completedAt: completedAt,
            durationSeconds: duration,
            qualityPassed: qualityPassed,
            qualityWarning: qualityWarning,
            nirs: nirs,
            eeg: eeg
        )
        return try saveRecordingFile(
            recording,
            profileID: profileID,
            participantSessionID: participantSessionID,
            scanID: sessionID
        )
    }

    private struct ImportedCSV {
        let columns: [String: [Double]]
    }

    private static func readCSV(at url: URL) throws -> ImportedCSV {
        let contents = try String(contentsOf: url, encoding: .utf8)
        let lines = contents.split(whereSeparator: \.isNewline)
        guard let header = lines.first else {
            throw NSError(
                domain: "HydroShotRecording",
                code: 6,
                userInfo: [NSLocalizedDescriptionKey: "The device recording CSV is empty."]
            )
        }
        let headers = header.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        let rows = lines.dropFirst().compactMap { line -> [Double]? in
            let cells = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cells.count == headers.count else { return nil }
            let values = cells.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            return values.count == headers.count ? values : nil
        }
        guard !rows.isEmpty else {
            throw NSError(
                domain: "HydroShotRecording",
                code: 7,
                userInfo: [NSLocalizedDescriptionKey: "The device recording CSV contains no usable data rows."]
            )
        }
        var columns = [String: [Double]]()
        for (index, name) in headers.enumerated() {
            columns[name] = rows.map { $0[index] }
        }
        return ImportedCSV(columns: columns)
    }

    private static func samplingRate(_ times: [Double]) -> Double {
        guard let first = times.first, let last = times.last, last > first else { return 0 }
        return Double(times.count - 1) / (last - first)
    }

    private static func saveRecordingFile(
        _ recording: RecordingDataFile,
        profileID: UUID,
        participantSessionID: UUID,
        scanID: UUID
    ) throws -> URL {
        let root = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = root
            .appendingPathComponent("HydroShotRecordings", isDirectory: true)
            .appendingPathComponent(profileID.uuidString, isDirectory: true)
            .appendingPathComponent(participantSessionID.uuidString, isDirectory: true)
            .appendingPathComponent(scanID.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("session.json")
        try recording.write(to: url)
        return url
    }
}
