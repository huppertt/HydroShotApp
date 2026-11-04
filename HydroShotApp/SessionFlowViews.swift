import SwiftData
import SwiftUI
import UIKit

struct SessionSelectionScreen: View {
    let profileID: UUID
    let onSelect: (UUID) -> Void

    @Query(sort: \ParticipantSession.startedAt) private var sessions: [ParticipantSession]
    @State private var showingNewSessionConfirmation = false
    @Environment(\.modelContext) private var modelContext
    @State private var errorMessage: String?

    private var todaysSessions: [ParticipantSession] {
        sessions
            .filter {
                $0.profileID == profileID &&
                    Calendar.current.isDateInToday($0.startedAt)
            }
            .sorted { $0.startedAt < $1.startedAt }
    }

    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose your session")
                    .font(.largeTitle.bold())
                Text("Continue today’s session, or start a separate session.")
                    .foregroundStyle(.secondary)

                ForEach(todaysSessions) { session in
                    Button {
                        onSelect(session.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Continue Session from Today")
                                .font(.headline)
                            Text(session.startedAt.formatted(date: .complete, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                    }
                    .buttonStyle(PrimaryActionStyle())
                }

                Button {
                    createSession()
                } label: {
                    Label("Create New Session", systemImage: "plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(SecondaryActionStyle())

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(AppPalette.warning)
                }
                Spacer()
            }
            .padding()
            .frame(maxWidth: 620)
        }
        .navigationTitle("Session")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func createSession() {
        let session = ParticipantSession(profileID: profileID)
        modelContext.insert(session)
        do {
            try modelContext.save()
            onSelect(session.id)
        } catch {
            modelContext.rollback()
            errorMessage = "The new session could not be saved: \(error.localizedDescription)"
        }
    }
}

struct DrinkProfileSelectionScreen: View {
    @Query(sort: \ParticipantProfile.name) private var profiles: [ParticipantProfile]
    let onSelect: (ParticipantProfile) -> Void
    let onCreateProfile: (ParticipantProfile) -> Void
    @State private var showingCreateProfile = false

    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    BrainWaveDrinkBranding()
                    Text("Who had a drink?")
                        .font(.largeTitle.bold())
                    Text("Choose the profile to add this drink to.")
                        .foregroundStyle(.secondary)
                    ForEach(profiles) { profile in
                        Button {
                            onSelect(profile)
                        } label: {
                            HStack {
                                ProfileNameLabel(name: profile.name, profileID: profile.id).font(.headline)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .padding()
                            .background(AppPalette.card, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        showingCreateProfile = true
                    } label: {
                        Label("Create new profile", systemImage: "person.badge.plus")
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(SecondaryActionStyle())
                }
                .padding()
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Select profile")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingCreateProfile) {
            CreateDrinkProfileSheet(onCreate: onCreateProfile)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }
}

private struct CreateDrinkProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var name = ""
    @State private var errorMessage: String?
    let onCreate: (ParticipantProfile) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .navigationTitle("New profile")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: createProfile)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func createProfile() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let profile = ParticipantProfile(name: trimmed)
        modelContext.insert(profile)
        do {
            try modelContext.save()
            dismiss()
            onCreate(profile)
        } catch {
            modelContext.delete(profile)
            errorMessage = "The profile could not be saved: \(error.localizedDescription)"
        }
    }
}

struct DrinkLogScreen: View {
    let profile: ParticipantProfile
    let onSaved: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var drinkTime = Date.now
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Log Brain Wave Drink")
                    .font(.largeTitle.bold())
                ProfileNameLabel(name: profile.name, profileID: profile.id, prefix: "Profile: ")
                    .font(.headline)
                    .foregroundStyle(AppPalette.cyan)
                Text("Select the approximate time you had Brain Wave.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                DrinkTimePicker(selection: $drinkTime)
                    .frame(maxWidth: .infinity)
                    .frame(height: 190)
                    .background(AppPalette.card, in: RoundedRectangle(cornerRadius: 18))

                Text("You can backdate when you had Brain Wave or choose up to two hours from now.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(AppPalette.warning)
                }

                Button(action: saveDrink) {
                    Label("Save Brain Wave time", systemImage: "checkmark")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(PrimaryActionStyle())
                Spacer()
            }
            .padding()
            .frame(maxWidth: 520)
        }
        .navigationTitle("Brain Wave log")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func saveDrink() {
        guard drinkTime <= (Calendar.current.date(byAdding: .hour, value: 2, to: .now) ?? .now) else {
            errorMessage = "Drink time can be no more than two hours in the future."
            return
        }
        let log = HydroShotDrinkLog(profileID: profile.id, loggedAt: drinkTime)
        modelContext.insert(log)
        var exportURL: URL?
        do {
            exportURL = try writeDrinkLogJSON(log)
            try modelContext.save()
            onSaved()
        } catch {
            let saveError = error.localizedDescription
            modelContext.delete(log)
            if let exportURL {
                do {
                    try FileManager.default.removeItem(at: exportURL)
                } catch {
                    errorMessage = "The drink log could not be saved to the database (\(saveError)); its JSON export also could not be removed (\(error.localizedDescription))."
                    return
                }
            }
            errorMessage = "The Brain Wave log could not be saved: \(saveError)"
        }
    }

    private func writeDrinkLogJSON(_ log: HydroShotDrinkLog) throws -> URL {
        let documents = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = documents
            .appendingPathComponent("HydroShotRecordings", isDirectory: true)
            .appendingPathComponent(profile.id.uuidString, isDirectory: true)
            .appendingPathComponent("drink-logs", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let export = HydroShotDrinkLogFile(
            formatVersion: 1,
            id: log.id,
            profileID: profile.id,
            profileName: profile.name,
            approximateDrinkTime: log.loggedAt,
            loggedAt: .now
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = directory.appendingPathComponent("\(log.id.uuidString).json")
        try encoder.encode(export).write(to: url, options: .atomic)
        return url
    }
}

private struct HydroShotDrinkLogFile: Codable {
    let formatVersion: Int
    let id: UUID
    let profileID: UUID
    let profileName: String
    let approximateDrinkTime: Date
    let loggedAt: Date
}

struct SessionReviewSelectionScreen: View {
    private struct Entry: Identifiable {
        let id: UUID
        let startedAt: Date
        let scanCount: Int
        let isLegacyGroup: Bool
    }

    let profileID: UUID
    let onSelect: (UUID) -> Void

    @Query(sort: \ParticipantSession.startedAt) private var participantSessions: [ParticipantSession]
    @Query(sort: \RecordingSession.startedAt) private var scans: [RecordingSession]

    private var entries: [Entry] {
        let profileScans = scans.filter { $0.profileID == profileID }
        let explicit = participantSessions
            .filter { $0.profileID == profileID }
            .compactMap { session -> Entry? in
                let count = profileScans.filter { $0.participantSessionID == session.id }.count
                guard count > 0 else { return nil }
                return Entry(id: session.id, startedAt: session.startedAt, scanCount: count, isLegacyGroup: false)
            }

        let unassigned = Dictionary(grouping: profileScans.filter { $0.participantSessionID == nil }) {
            Calendar.current.startOfDay(for: $0.startedAt)
        }
        let legacy = unassigned.values.compactMap { dayScans -> Entry? in
            guard let first = dayScans.min(by: { $0.startedAt < $1.startedAt }) else { return nil }
            return Entry(id: first.id, startedAt: first.startedAt, scanCount: dayScans.count, isLegacyGroup: true)
        }
        return (explicit + legacy).sorted { $0.startedAt > $1.startedAt }
    }

    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Choose a day")
                        .font(.largeTitle.bold())
                    Text("Select a day's session to view daily trends across its scans.")
                        .foregroundStyle(.secondary)
                    ForEach(entries) { entry in
                        Button {
                            onSelect(entry.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(entry.startedAt.formatted(date: .complete, time: .shortened))
                                        .font(.headline)
                                    Text("\(entry.scanCount) \(entry.scanCount == 1 ? "scan" : "scans")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .padding()
                            .background(AppPalette.card, in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                    if entries.isEmpty {
                        ContentUnavailableView(
                            "No sessions yet",
                            systemImage: "calendar",
                            description: Text("Recorded sessions will appear here.")
                        )
                    }
                }
                .padding()
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Daily Trends")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct DrinkTimePicker: UIViewRepresentable {
    @Binding var selection: Date

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = .dateAndTime
        picker.preferredDatePickerStyle = .wheels
        picker.minuteInterval = 5
        picker.maximumDate = Calendar.current.date(byAdding: .hour, value: 2, to: .now)
        picker.date = selection
        picker.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        picker.maximumDate = Calendar.current.date(byAdding: .hour, value: 2, to: .now)
        if Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: picker.date) !=
            Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: selection) {
            picker.setDate(selection, animated: false)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    final class Coordinator: NSObject {
        @Binding private var selection: Date

        init(selection: Binding<Date>) {
            _selection = selection
        }

        @objc func changed(_ sender: UIDatePicker) {
            selection = sender.date
        }
    }
}
