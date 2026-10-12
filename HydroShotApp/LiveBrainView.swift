import Foundation
import Combine
import MuseKit
import MendiSereniBrainKit
import SwiftData
import SwiftUI

@MainActor
final class LiveBrainController: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var metrics: SessionSummaryMetrics?
    @Published private(set) var firstLiveMetrics: SessionSummaryMetrics?
    @Published private(set) var elapsedSeconds = 0
    @Published private(set) var statusMessage = "Start to begin live monitoring."
    @Published private(set) var errorMessage: String?

    private let windowDuration: TimeInterval = 30
    private var startedAt: Date?
    private var timer: Timer?
    private var device: CaptureDevice?
    private var museRecordingDirectory: URL?

    func start(device: CaptureDevice) {
        guard !isRunning else { return }
        errorMessage = nil
        metrics = nil
        firstLiveMetrics = nil
        elapsedSeconds = 0

        if device.usesMuseKit {
            let muse = DeviceRuntime.muse
            guard muse.connectedDeviceName != nil else {
                errorMessage = "Connect a Muse headset before starting Live Brain View."
                statusMessage = "Muse is not connected."
                return
            }
            guard !muse.isRecording else {
                errorMessage = "Muse is already recording another session. Stop that session before starting Live Brain View."
                statusMessage = "Muse is busy."
                return
            }
            let configuration = MuseTaskConfiguration(
                record: MuseRecordFlags(nirs: true, eeg: device.includesEEG, accel: false),
                enableRealtimeProcessing: true,
                enableNeuroFeedback: false,
                expectedEvents: []
            )
            guard let directory = muse.startRecording(
                taskName: "live-brain-view-\(UUID().uuidString)",
                configuration: configuration
            ) else {
                errorMessage = "MuseKit could not start the live stream."
                statusMessage = "Could not start Muse."
                return
            }
            museRecordingDirectory = directory
            muse.recordEvent(label: "live_brain_view_start", type: .startAcquisition)
        } else {
            let mendi = MendiManager.shared
            guard mendi.isConnected else {
                errorMessage = "The Mendi NIRS device is disconnected."
                statusMessage = "Mendi is not connected."
                return
            }
            if device.includesEEG, !EEGManager.shared.isConnected {
                errorMessage = "The SereniBrain EEG device is disconnected."
                statusMessage = "SereniBrain is not connected."
                return
            }
            mendi.startCollection()
            if device.includesEEG {
                EEGManager.shared.startCollection()
            }
        }

        self.device = device
        startedAt = .now
        isRunning = true
        statusMessage = "Values will appear once we collect a bit of data… please hold still."
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshLiveMetrics()
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        timer?.invalidate()
        timer = nil

        if device?.usesMuseKit == true {
            DeviceRuntime.muse.stopRecording()
            if let museRecordingDirectory {
                do {
                    try FileManager.default.removeItem(at: museRecordingDirectory)
                } catch {
                    errorMessage = "Live monitoring stopped, but temporary Muse files could not be removed: \(error.localizedDescription)"
                }
            }
            museRecordingDirectory = nil
        } else {
            MendiManager.shared.stopCollection()
            if device?.includesEEG == true {
                EEGManager.shared.stopCollection()
            }
        }

        isRunning = false
        statusMessage = errorMessage == nil ? "Live monitoring stopped." : "Live monitoring stopped with a cleanup warning."
    }

    private func refreshLiveMetrics() {
        guard isRunning, let device, let startedAt else { return }
        elapsedSeconds = Int(Date().timeIntervalSince(startedAt))

        do {
            let snapshot: (nirs: [String: [Double]], eeg: [String: [Double]]?, duration: TimeInterval)?
            if device.usesMuseKit {
                snapshot = try museSnapshot()
            } else {
                snapshot = mendiSnapshot(device: device)
            }
            guard let snapshot else {
                statusMessage = "Values will appear once we collect a bit of data… please hold still."
                return
            }
            let updatedMetrics = try SessionSummaryAnalyzer.analyzeLive(
                device: device,
                nirsColumns: snapshot.nirs,
                eegColumns: snapshot.eeg,
                duration: snapshot.duration
            )
            metrics = updatedMetrics
            if firstLiveMetrics == nil {
                firstLiveMetrics = updatedMetrics
            }
            errorMessage = nil
            statusMessage = "Live values use the most recent \(Int(windowDuration)) seconds and refresh once per second."
        } catch {
            statusMessage = metrics == nil
                ? "Values will appear once we collect a bit of data… please hold still."
                : "Waiting for enough clean samples to calculate live values."
            errorMessage = error.localizedDescription
        }
    }

    private func mendiSnapshot(
        device: CaptureDevice
    ) -> (nirs: [String: [Double]], eeg: [String: [Double]]?, duration: TimeInterval)? {
        let mendi = MendiManager.shared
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
        guard sourceColumns.count == headers.count,
              let totalCount = sourceColumns.map(\.count).min(),
              totalCount >= Int(8 * 31.2)
        else { return nil }

        let sampleRate = 31.2
        let windowCount = Int(windowDuration * sampleRate)
        let startIndex = max(0, totalCount - windowCount)
        let count = totalCount - startIndex
        var nirsColumns = Dictionary(uniqueKeysWithValues: zip(headers, sourceColumns).map {
            ($0.0, Array($0.1[startIndex..<totalCount]))
        })
        nirsColumns["time"] = (0..<count).map { Double($0) / sampleRate }

        var eegColumns: [String: [Double]]?
        if device.includesEEG {
            let eegValues = EEGManager.shared.eegdata
            let eegCount = min(eegValues.count, Int(windowDuration * 250.12))
            if eegCount >= 256 {
                eegColumns = [
                    "value": Array(eegValues.suffix(eegCount)),
                    "time": (0..<eegCount).map { Double($0) / 250.12 },
                ]
            }
        }
        return (nirsColumns, eegColumns, Double(count) / sampleRate)
    }

    private func museSnapshot() throws -> (
        nirs: [String: [Double]],
        eeg: [String: [Double]]?,
        duration: TimeInterval
    )? {
        guard let directory = museRecordingDirectory else { return nil }
        let opticsURL = directory.appendingPathComponent("optics.csv")
        guard FileManager.default.fileExists(atPath: opticsURL.path) else { return nil }
        let nirsColumns = try Self.readRecentCSVColumns(
            at: opticsURL,
            windowDuration: windowDuration
        )
        guard let times = nirsColumns["time"],
              let firstTime = times.first,
              let lastTime = times.last,
              lastTime - firstTime >= 8
        else { return nil }

        let eegURL = directory.appendingPathComponent("eeg.csv")
        let eegColumns: [String: [Double]]?
        if FileManager.default.fileExists(atPath: eegURL.path) {
            let parsed = try Self.readRecentCSVColumns(at: eegURL, windowDuration: windowDuration)
            let sampleCount = parsed.values.map(\.count).min() ?? 0
            eegColumns = sampleCount >= 256 ? parsed : nil
        } else {
            eegColumns = nil
        }
        return (nirsColumns, eegColumns, lastTime - firstTime)
    }

    private static func readRecentCSVColumns(
        at url: URL,
        windowDuration: TimeInterval
    ) throws -> [String: [Double]] {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        guard fileSize > 0 else { return [:] }

        handle.seek(toFileOffset: 0)
        let headerData = handle.readData(ofLength: 4096)
        guard let headerText = String(data: headerData, encoding: .utf8),
              let headerLine = headerText.split(whereSeparator: \.isNewline).first
        else {
            throw LiveBrainError.invalidCSV(url.lastPathComponent)
        }
        let headers = headerLine.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        let tailSize: UInt64 = 1_048_576
        let offset = fileSize > tailSize ? fileSize - tailSize : 0
        handle.seek(toFileOffset: offset)
        var tail = handle.readDataToEndOfFile()
        if offset > 0, let newline = tail.firstIndex(of: 0x0A) {
            tail = Data(tail[tail.index(after: newline)...])
        }
        guard let text = String(data: tail, encoding: .utf8) else {
            throw LiveBrainError.invalidCSV(url.lastPathComponent)
        }

        var columns = Dictionary(uniqueKeysWithValues: headers.map { ($0, [Double]()) })
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count == headers.count else { continue }
            let values = fields.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            guard values.count == headers.count else { continue }
            for (index, header) in headers.enumerated() {
                columns[header, default: []].append(values[index])
            }
        }

        guard let times = columns["time"], let lastTime = times.last else { return columns }
        let firstIndex = times.firstIndex { lastTime - $0 <= windowDuration } ?? 0
        for header in headers {
            let values = columns[header, default: []]
            columns[header] = Array(values[firstIndex...])
        }
        return columns
    }

    private enum LiveBrainError: LocalizedError {
        case invalidCSV(String)

        var errorDescription: String? {
            switch self {
            case .invalidCSV(let fileName):
                "Live Muse data in \(fileName) could not be read."
            }
        }
    }
}

struct LiveBrainView: View {
    let profileID: UUID
    let profileName: String
    let participantSessionID: UUID?
    let sessionDay: Date?
    let device: CaptureDevice

    @Query(sort: \RecordingSession.startedAt) private var allSessions: [RecordingSession]
    @StateObject private var controller = LiveBrainController()

    private var intakeMetrics: SessionSummaryMetrics? {
        allSessions.first {
            guard $0.profileID == profileID else { return false }
            if let participantSessionID {
                return $0.participantSessionID == participantSessionID
            }
            guard let sessionDay else { return false }
            return $0.participantSessionID == nil &&
                Calendar.current.isDate($0.startedAt, inSameDayAs: sessionDay)
        }?.summaryMetrics
    }

    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 6) {
                        Text("Live Brain View")
                            .font(.largeTitle.bold())
                        Text("\(profileName) · \(device.title)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    DeviceBatteryStatusView(device: device)

                    ColorfulBrainIllustration(
                        metrics: SummaryBrainMetrics(
                            controller.metrics,
                            intake: intakeMetrics ?? controller.firstLiveMetrics
                        )
                    )
                        .frame(maxWidth: 520)
                        .frame(height: 300)
                        .padding(12)
                        .background(.black, in: RoundedRectangle(cornerRadius: 20))
                        .accessibilityLabel("Brain color intensity updates with tissue oxygen, cerebral blood flow, and alpha and beta EEG power")

                    Button(action: toggleMonitoring) {
                        Label(
                            controller.isRunning ? "Stop" : "Start",
                            systemImage: controller.isRunning ? "stop.fill" : "play.fill"
                        )
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity)
                        .padding()
                    }
                    .buttonStyle(PrimaryActionStyle())
                    .frame(maxWidth: 420)

                    if controller.isRunning {
                        Text(elapsedTime)
                            .font(.system(.title2, design: .rounded).monospacedDigit())
                            .foregroundStyle(AppPalette.cyan)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        liveMetric("Heart rate", value: controller.metrics?.heartRateBPM, suffix: "bpm", color: AppPalette.cyan)
                        liveMetric("Tissue oxygen", value: controller.metrics?.tissueOxygenSaturationPercent, suffix: "%", color: .blue)
                        liveMetric("Cerebral blood flow", value: controller.metrics?.cerebralBloodFlowAU, suffix: "a.u.", color: AppPalette.green)
                        liveMetric("Alpha / delta power", value: controller.metrics?.alphaToDeltaRatio, suffix: "ratio", color: .purple)
                        liveMetric("Beta / delta power", value: controller.metrics?.betaToDeltaRatio, suffix: "ratio", color: .yellow)
                    }

                    Text(controller.statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if let errorMessage = controller.errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(AppPalette.warning)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(20)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Live Brain View")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { controller.stop() }
    }

    private var elapsedTime: String {
        let minutes = controller.elapsedSeconds / 60
        let seconds = controller.elapsedSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func toggleMonitoring() {
        if controller.isRunning {
            controller.stop()
        } else {
            controller.start(device: device)
        }
    }

    private func liveMetric(_ title: String, value: Double?, suffix: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value.flatMap { $0.isFinite ? String(format: "%.1f %@", $0, suffix) : nil } ?? "—")
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .padding(12)
        .background(AppPalette.card, in: RoundedRectangle(cornerRadius: 14))
    }
}
