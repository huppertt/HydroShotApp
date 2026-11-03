# Brain Viewer

Brain Viewer is an iOS app for collecting and reviewing fNIRS, EEG, and cognitive-task
sessions. Brain Wave is the drink/product name shown in the app; it is not the app's name.

The app is built with SwiftUI and SwiftData. Device capture and signal-quality estimators
for Mendi and SereniBrain live in the local `MendiSereniBrainKit` package; Muse support is
provided by the local MuseKit package referenced by the Xcode project.

## Project map

| File or directory | Responsibility |
| --- | --- |
| `HydroShotApp/AppFlowViews.swift` | Root navigation, welcome screen, profile selection, and top-level routes. |
| `HydroShotApp/AppModels.swift` | Capture-device modality mapping and SwiftData profile, participant-session, and recording models. |
| `HydroShotApp/ConnectionAndQualityViews.swift` | BLE device selection, signal-quality UI, and session-mode selection. |
| `HydroShotApp/SignalCheckController.swift` | Quality-check acquisition, scan/task capture, file persistence, and post-capture analysis orchestration. |
| `HydroShotApp/CognitiveTaskViews.swift` | Cognitive task instructions, task controllers, task event timing, and task result views. |
| `HydroShotApp/RecordingDataFile.swift` | Versioned JSON format for raw signal samples, task performance, and derived analysis. |
| `HydroShotApp/SessionSummaryAnalysis.swift` | Offline health-summary metrics and preparation of task signal series. |
| `HydroShotApp/TaskGLMAnalysis.swift` | Task GLM fitting, activation estimates, and their summary visualizations. |
| `HydroShotApp/LiveBrainView.swift` | Live signal dashboard and streaming metric time courses. |
| `HydroShotApp/HealthDashboardViews.swift` | Profile, health, cognitive-performance, and recording review screens. |
| `MendiSereniBrainKit/` | Local Swift package for Mendi fNIRS and SereniBrain EEG Bluetooth capture and quality estimation. |

## Main data flow

1. A profile is selected before device selection or device-free cognitive tasks.
2. `CaptureDevice` identifies the requested modality or combination. Availability is based
   on discovered/connected hardware; a single available device is selected automatically.
3. Hardware sessions run a short signal-quality check before the user chooses a scan,
   live view, or cognitive task. The screen shows the current check result and permits
   another check; earlier attempts are not shown or persisted as scan recordings.
4. Captured signals and task performance are written to a versioned `session.json` file
   under the app's Documents directory:

   `HydroShotRecordings/<profile UUID>/<participant-session UUID>/<recording UUID>/session.json`

   SwiftData stores profile/session metadata and the recording's associated file path,
   quality outcome, and serialized summaries. Recordings are local to the app unless the
   user exports or otherwise transfers them.
5. Cognitive-task recordings retain task phase timing. After capture, the app computes
   task-related activity estimates and rest-period health summaries from the recording.
   A task performed without a device stores its performance data but has no physiological
   analysis.
6. Review screens load recordings for the selected profile and present summary metrics,
   cognitive-task trends/details, and available brain-activity results.

## Muse Athena connection and contact feedback

The MuseKit backend targets Muse Athena and offers only combined fNIRS + EEG for new
connections. Single-modality Muse enum values remain supported when reading older recordings.
The quality graphic and feedback list summarize five areas in subject-left-to-right order:

- Left EEG: TP9.
- Left fNIRS: both left short- and long-separation contacts.
- Forehead EEG: AF7 and AF8 (FPZ is the reference, not a separately graded channel).
- Right fNIRS: both right short- and long-separation contacts.
- Right EEG: TP10.

A grouped area passes only when every required contact in it has a passing result.
Missing measurements are reported as unavailable. Grouping is display-only: recorded
samples, per-channel quality estimation, and the overall quality gate are unchanged.

Battery handling resides in the shared local MuseKit dependency. It reads standard BLE
Battery Level (`180F` / `2A19`) when exposed, Muse control-channel status (`"bp"` already in
percent), and streamed battery packets (little-endian state of charge divided by 256,
also already in percent). The worn Athena tested on November 3, 2026 exposed service
`FE8D`, not `180F`; its control replies supplied a live battery percentage. Battery
readings are cleared when connecting/disconnecting so a previous headset's level is not
reused. The shared MuseKit source changes must accompany this app when moving it to
another checkout or machine.

## Task activity analysis

`SessionSummaryAnalysis` aligns recorded samples and task phase events. `TaskGLMAnalysis`
creates a task on/off boxcar and convolves it with the app's canonical HRF basis. The
fNIRS model includes the matching short-separation signal when available and a constant
intercept; the EEG model evaluates alpha and beta band-power time courses and includes
short-separation regressors when available. The task beta and its t/p estimates are fit
using the app's autoregressive iteratively reweighted least-squares (AR-IRLS) procedure.
Paired left/right HbO2 and HbR fits are also combined into the app's joint T-squared
activation display when their covariance estimate is available.

These outputs are experimental, derived estimates; they are not a clinical diagnosis.
Analysis failures are stored with the recording so review can distinguish missing
analysis from a zero-valued estimate.

## Signal-quality notes

SereniBrain EEG samples are decoded as signed 24-bit values and are currently treated as
raw ADC units; the app has no documented conversion to microvolts. The EEG SD thresholds
and artifact limits in `MendiSignalQuality.swift` are provisional, hardware-specific
heuristics, not calibrated clinical cutoffs. The current full-window SD grades are
excellent below 500 raw units, intermediate from 500 through 3,500, and poor above 3,500.
Per-second artifact and peak-to-peak checks can still mark a window poor independently.
Recent repeated checks showed large SD and artifact-fraction variation even when packet
sizes and sample-counter continuity were mostly stable. BLE framing diagnostics can
identify some transport anomalies, but a clean counter sequence does not establish that
the physiological signal is good. Do not change the EEG start/stop command bytes without
reliable protocol evidence.

The app is intended for informational wellness and research use, not to diagnose, treat,
cure, or prevent disease.

## Build and test

Open `HydroShotApp.xcodeproj` in Xcode and build the `HydroShotApp` scheme for an iOS
Simulator or a provisioned device.

Build from the repository root:

```sh
xcodebuild -project HydroShotApp.xcodeproj \
  -scheme HydroShotApp \
  -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  build
```

Run the Mendi/SereniBrain package tests:

```sh
swift test \
  --package-path MendiSereniBrainKit \
  --build-path /tmp/BrainViewer-MendiSereniBrainKit-Test
```

If a local machine's build environment encounters signing or derived-data issues, use a
fresh temporary build directory rather than modifying project signing settings.
