# Brain Viewer

Brain Viewer is an iOS app for collecting and reviewing fNIRS, EEG, and cognitive-task
sessions. Brain Wave is the drink/product name shown in the app; it is not the app's name.

The app is built with SwiftUI and SwiftData. Device capture and signal-quality estimators
for Mendi and SereniBrain live in the local `MendiSereniBrainKit` package; Muse support is
provided by the local `MuseKit` package. Both packages are in this repository.
The welcome, live, review, and recording-summary screens share the Brain Viewer /
Brain Wave branding header.

For the developer handover, see the [architecture and screen guide](Documentation/Developer_Architecture_Guide.md).

## License

Copyright (c) 2026 Theodore Huppert.

This project is licensed under the [GNU Lesser General Public License, version 3](LICENSE).
The LGPL incorporates the [GNU General Public License, version 3](COPYING).
Third-party components may have separate terms; see the architecture guide's
notes on MuseKit and OpenMuse before redistribution.

## Acknowledgments

MuseKit builds on [OpenMuse](https://github.com/DominiqueMakowski/OpenMuse).
We also thank [amused-Py](https://github.com/Amused-EEG/amused-py) for identifying
the communication protocol and [AbosaSzakal's parser](https://github.com/AbosaSzakal/MuseAthenaDataformatParser)
for documenting the data structure.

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
| `HydroShotApp/LiveBrainRecording.swift` | Pause/resume segment retention and profile-associated live recording persistence. |
| `HydroShotApp/HealthDashboardViews.swift` | Profile, health, cognitive-performance, and recording review screens. |
| `HydroShotApp/ProfileDataPackage.swift` | Isolated profile metadata/raw-file ZIP export and missing-file manifest. |
| `HydroShotApp/LocalProfileTransfer.swift` | Temporary Wi-Fi-only HTTP download server, access code, timeouts, and cleanup. |
| `HydroShotApp/ProfileTransferView.swift` | Private-network consent and step-by-step computer download instructions. |
| `MendiSereniBrainKit/` | Local Swift package for Mendi fNIRS and SereniBrain EEG Bluetooth capture and quality estimation. |
| `MuseKit/` | Local Swift package for Muse Athena Bluetooth capture, decoding and signal quality. |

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

## Transfer a profile to a local computer

In **Profile**, immediately above Delete Profile, choose **Transfer Data to Local
Computer**. The button is disabled without an active local IPv4 Wi-Fi connection.
No internet connection, cloud upload, desktop companion app, or USB transfer is used.

1. Connect the iPhone and Mac/Windows computer to the same trusted private network
   (for example home Wi-Fi). A wired computer on that router may also work.
   Guest, hotel, school, and corporate networks often isolate clients and will
   not work; VPNs and firewalls can also interfere.
2. Read and acknowledge the warning: both HTTP and the ZIP are **unencrypted**.
   The temporary access code restricts access but is not encryption. Do not use
   public/shared Wi-Fi for this feature.
3. Prepare the transfer and allow iOS Local Network permission if requested.
4. Keep Brain Viewer open and the phone unlocked. On the computer, type the
   exact `http://address:port` shown on the phone into the browser address bar,
   not a search field. Enter the phone's temporary 8-digit access code.
5. Click Download Data ZIP. Depending on browser settings, choose a save folder
   or find the file in Downloads. The app cannot force a desktop Save dialog.
6. Confirm the download, then tap End Transfer. Double-click the ZIP on Mac,
   or use Extract All on Windows.

The listener is restricted to the phone's Wi-Fi address/interface. It serves only
a generic landing page and an authenticated ZIP download, not a file browser.
It expires after ten minutes, ends on Wi-Fi address changes/disconnection, and
stops on backgrounding or closing the transfer screen. Codes are newly generated
for every transfer. Requests are bounded, idle connections time out, and ten
invalid requests end the transfer. Active transfers keep the phone awake.
Temporary export files are removed when the transfer ends; originals are untouched.

The ZIP contains `ProfileData/profile.json` (format version 1) with the selected
profile's metadata, participant sessions, recording metadata, all stored
cognitive/analysis JSON and errors, and drink-log timestamps. `ProfileData/data/`
contains only that profile's raw recording/drink files. Duplicate modality
references are included once. `manifest.json` lists included raw paths and any
referenced files that are no longer available; the phone prominently warns if
the ZIP is not a complete raw-data backup. Old sandbox prefixes are rebased onto
the current profile directory. Foreign profile references and symbolic links
fail explicitly rather than exposing other data. Device-free cognitive results
are included from SwiftData even when there is no raw file. The shared SwiftData
database itself is never exported.

If connection fails, verify the network and allow Local Network in iPhone
Settings → Apps → Brain Viewer. Restart the transfer to obtain a fresh address
and code. IPv6-only Wi-Fi is not currently supported.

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

Battery handling resides in the repository's local MuseKit package. It reads standard BLE
Battery Level (`180F` / `2A19`) when exposed, Muse control-channel status (`"bp"` already in
percent), and streamed battery packets (little-endian state of charge divided by 256,
also already in percent). The worn Athena tested on November 3, 2026 exposed service
`FE8D`, not `180F`; its control replies supplied a live battery percentage. Battery
readings are cleared when connecting/disconnecting so a previous headset's level is not
reused. The repository's MuseKit is a copy of the previously shared package; changes
in the original external package are not synchronized automatically.

Initial Muse scans requested while CoreBluetooth is still initializing are retained
and started when it becomes powered on; leaving the device screen cancels that request.
An already-connected Muse remains available instead of being disconnected merely to
rediscover it. Battery display prioritizes standard BLE Battery Level, then explicit
control-status percentage, then streamed SOC as a fallback. Values and diagnostic source
readings are cleared per connection. A connection check on November 4 reported 15.02%
from the headset control status, agreeing with the commercial Muse app's 15% display;
charging duration alone does not establish the headset's actual state of charge.

Standalone Mendi uses its own battery: standard BLE Battery Level if exposed, otherwise
the vendor ADC characteristic (`FC3EABB4-C6C4-49E6-922A-6E551C455AF5`). Its voltage-derived
percentage maps 3.60–4.10 V to 0–100%, matching Mendi's documented app gauge. The standalone
headset checked on November 4 exposed no standard Battery Service; 3,659 mV yielded 12%,
matching the commercial app. Brain Recorder (NIRS-EEG) displays only the SereniBrain battery
percentage because that PCB controls the hybrid's shared battery.

## Live Brain View

The live screen uses its own frontal blue brain illustration. Left and right frontal
overlays independently follow the existing pulse-derived flow estimator for each long
fNIRS channel. Colors adapt to the last 60 valid estimates, with an initial 15% and
subsequent 2% minimum relative scale; they are not absolute blood-flow units or clinical
severity grades. Missing regional estimates hide that overlay; no synthetic variation
is added. The flow card emphasizes percentage change from its first valid live estimate
and also shows the underlying estimate in arbitrary units.

Metrics refresh once per second using up to 30 seconds of recent samples. Initial fNIRS
values need at least eight seconds and may take longer with noisy signals. EEG charts
show alpha/delta or beta/delta power ratios, not raw EEG waveforms. The card shows the
alpha/beta ratio derived from those summary ratios. Tapping a metric opens its time
course. Values remain unavailable until enough usable samples are received.

Pause stops acquisition rather than just freezing the display. Resume retains earlier
samples in the same logical session. The timer excludes pauses. Stop saves raw signals,
summary metrics (or a summary-analysis error), and profile/session associations; saving
is retriable without intentionally creating duplicate records. The Home, Trends, Live
View, Sessions, and Profile buttons are disabled while recording; navigating while
paused saves first. Leaving the foreground also pauses acquisition.
If a selected modality never supplies samples, available signals are still saved,
with an explicit missing-modality warning, a failed quality flag, and an analysis error.

Paused segments are stitched on a pause-free axis, preserving samples and channel
alignment. Each stream starts a segment at the active-time offset or after its previous
last sample, whichever is later. Segment boundaries are not separately encoded in the
current recording format; full-recording analyses may therefore include discontinuities
at resume boundaries. Raw signals remain available for subsequent analysis.

Muse EEG analysis uses one-second epochs, requires every recorded scalp channel to pass,
and requires at least half the epochs to be acceptable. Its limits remain SD from 0.2
to below 50 microvolts, robust peak-to-peak from 1 to below 150 microvolts, and maximum
absolute deviation **from the epoch mean** below 250 microvolts. Removing the DC offset
for this last check avoids rejecting otherwise usable Athena samples solely because
of their ADC baseline. This does not relax the contact-quality thresholds. Existing
stored summaries are not automatically recomputed.

## Full data review

Review requires an explicit profile selection before showing data. The shared Brain
Viewer / Brain Wave header sits above the profile picker and two trend buttons:

- **View Weekly Trends** shows trends across recorded sessions, preserving the existing
  per-session aggregation. This is not a calendar-week filter.
- **View Daily Trends** first asks for a day's session, then shows its individual scans.
  Separate sessions on the same date remain separate choices. Older unassigned scans
  are grouped by calendar day and profile.

The review navigation bar provides Home, Trends (highlighted), Collect Brain Data, and
Profile. Trends returns to the main weekly dashboard while retaining the selected
profile. Collect Brain Data opens device selection for that profile, or profile
selection first if none is selected. Profile is disabled until a profile is selected.
The same branding/navigation is available in category/task detail sheets; the former
top profile button and session-count-card navigation have been removed.

Daily view reports the number of recording scans, with a timestamp picker to open an
individual recording in the same layout as the post-scan summary. Back returns to the
selected daily dashboard. Its brain strip includes all recordings in the selected
session/day and highlights the viewed scan, including older scans in the middle of the
sequence. Daily physiological detail plots include a 75-point-high brain strip above
each 150-point-high plot, using that variable's per-recording values.

## Recording summaries and flow scale

Post-scan and individual-recording summaries use the live frontal blue brain asset:
separate vertically stacked images for flow, brain tissue oxygenation, and (when EEG
was collected) alpha/beta ratio. Metric cards are on the right. A horizontal recording
strip defaults to flow, with tissue-oxygen and EEG toggles; post-scan view highlights
the newly completed scan, while historical review allows selecting any scan in the strip.
The pinned navigation provides Home, Trends, Live View, Sessions, and Profile.

These images show whole-recording values in both frontal ROIs, not independently
measured regional maps. Their fixed display scales use oxygen percentage / 100, and
flow or EEG ratio / (value + 1), so intensity comparisons remain consistent between
recordings. Missing/invalid values leave the brain uncolored. They are informational
illustrations, not spatial source localization or clinical severity.

Summary values are grouped into Neural Activity, Cardiovascular Health, and Cerebral
Vascular Health cards. For EEG without a valid analysis value, the summary image and
EEG recording-strip thumbnail are replaced with an explicit unavailable/quality-check
message and a reminder that this does not mean no brain activity. EEG not collected and
analysis errors are distinguished from a signal-quality rejection. The recording's
overall contact-quality flag is not used to suppress valid EEG when only another
modality failed. New EEG summaries preserve the rejected-epoch fraction even when there
are too few accepted epochs to report band ratios.
The cerebral vascular group is shown first beside the flow/oxygen brains, followed
by neural activity beside a valid EEG brain, then cardiovascular health beside a heart
illustration. Rejected EEG shows an explanation instead of a neural-value group or brain.
Devices without EEG have no EEG summary or EEG-strip entry; review hides the neural
category when no recordings in scope collected EEG. Heart-rate variability is displayed
as "Heart Rate Variability" without the estimator abbreviation.
The recording summary omits the technical ROI/provisional-calibration notes and retains
"Values are not clinically validated" with a non-FDA-approval/general-wellness disclaimer
excluding diagnosis, treatment, cure, mitigation, or prevention of disease/disorders.
Analysis errors remain separately visible. This copy is not a certification of FDA
compliance; the product's claims, regulatory status, and labeling require regulatory
review. See [FDA general-wellness guidance](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/general-wellness-policy-low-risk-devices).

Summary schema version 5 uses **mean-and-variance normalization** for Muse's
pulse-derived flow, retaining Mendi as the unchanged reference. Across twenty
30-second windows per November 4 ten-minute recording, the preceding schema-3
Muse scale had mean 1.4856976290719508 and sample variance 0.5065036983828667;
Mendi had mean 4.9725217072845105 and sample variance 1.0574842985063575.
The fixed mapping is:

`normalized Muse = 4.9725217072845105 + (old schema-3 Muse - 1.4856976290719508) * sqrt(1.0574842985063575 / 0.5065036983828667)`

Equivalently, `normalized Muse = raw proxy * 1444926.1583620273 + 2.8257983396220046`.
This **replaces**, not compounds, the previous schema-4 median-ratio multiplier.
It matches the training recordings' mean and variance; it does not continually
normalize each new recording or guarantee matching other recordings.
Mendi flow,
hemoglobin concentrations, optical calibration, and raw samples are unchanged by this
flow mapping (the separate optical calibration update is described below). This is
display harmonization, **not physiological cross-device calibration**; equal Muse and
Mendi a.u. values must not be interpreted as equal absolute perfusion. The same scale
is applied to live regional flow and new saved summaries. Legacy Muse summaries
are rescaled once when read through the recording model, without rewriting their files:
schema 1 used no multiplier, schema 2 used 10,000,000, schema 3 used 1,000,000,
and schema 4 used 4,097,120.1730943574. Each is first returned to the raw proxy
by dividing by its old multiplier, then the new gain and offset are applied once.
Schema-5 data is never normalized again, and missing flow remains missing.
This keeps existing review plots, brain images, and PDFs on the same display
scale as new recordings, while leaving their optical estimates unchanged.
The offset changes the arbitrary zero: a valid zero proxy maps to 2.8258 a.u.,
not zero. Flow percentage changes are now relative to these shifted display
units and are not directly comparable with percentages from earlier versions.
No clamping is added. Small nonzero values use
significant-digit formatting rather than misleadingly rounding to `0.0 a.u.`.

Flow graphic scales are transformed with the same gain/offset. Summary brains,
daily/weekly brain strips, and PDF brain overlays map normalized flow back onto
the original Muse visual range before applying the existing intensity curve.
Values at or below the shifted zero use the lowest intensity (not missing data).
Live regional overlays use the offset-corrected center for their noise floor,
preserving their original Muse sensitivity and adaptive color range. Mendi uses
the same visual range as normalized Muse. Numeric labels remain in normalized
units; chart axes already adapt to the actual plotted values. Tissue oxygenation
and EEG graphics are unchanged.

## Device-specific provisional optical calibration

New fNIRS summaries and live oxygenation/hemoglobin estimates use independent Muse
Athena and Mendi optical calibration defaults. Muse no longer borrows Mendi's
805 nm coefficient for other wavelengths. Calibration is selected by hardware
family, so Muse's supported modality aliases share its 730/850 nm coefficients;
Mendi-only sessions use their 660/805 nm calibration, while the combined Brain
Recorder has a separate 660/805 nm calibration. EEG-only and device-free sessions
have no optical calibration.

The November 4, 2026 comparison used sequential approximately ten-minute
quiet-rest recordings. Every channel passed the initial check and all thirty
20-second quality windows on each device. Independent coefficients were fitted
on the first five minutes and checked on the remaining five:

| Metric (held-out median) | Muse | Mendi |
| --- | ---: | ---: |
| Tissue oxygenation | 70.92% | 70.57% |
| HbO2 | 52.53 micromolar | 43.62 micromolar |
| HbR | 21.33 micromolar | 18.19 micromolar |

These are **provisional assumed-baseline estimates**, not validated absolute
measurements or a multi-user calibration. The existing model anchors training
data to assumed HbO2/HbR concentrations of 42/18 micromolar (70% tissue
oxygenation); no independent physiological reference was measured. Sequential
recordings also differ with physiology, placement, and time. Remaining hemoglobin
differences and the lack of independent cross-user validation must not be hidden.

The effective coefficients are 660: `0.02978205112274307`, 805:
`0.19722386184108887` for Mendi, and 730: `0.22863329278992175`, 850:
`0.2563792583031544` for Muse. Mendi and Muse family-specific override keys start
with `HydroShotApp.opticalCalibration.pairedRest20261104`; legacy calibration
keys are retained but do not override those defaults. The Brain Recorder's
November 12 calibration was fitted on the first five minutes of an approximately
ten-minute recording with all NIRS quality windows passing, then checked on the
remaining data.
Its coefficients are 660:
`0.028784340443536588`, 805: `0.14227338582376714`, stored under a separate
`HydroShotApp.opticalCalibration.brainRecorder.20261112` key. A prior user override
shared with Mendi is migrated to the Brain Recorder key on first use; subsequent
changes are independent. The fitted values anchor to the same assumed 42/18
micromolar reference and are provisional, not validated absolute concentrations.
Manual future overrides must contain finite positive coefficients at both of that
device's required wavelengths.

The Brain Recorder EEG quality gate remains separate from MUSE's. Current
Brain Recorder cutoffs are 3,500 raw units for standard deviation and 10,000 for
the robust peak-to-peak range, with 250-sample artifact windows and at least half
the subwindows required clean. The initial 10-second EEG check passed, but the
longer resting recording contained sustained high-amplitude artifacts; it was not
suitable to safely loosen or retune rejection thresholds. These raw-unit cutoffs
remain provisional pending cleaner, artifact-labeled recordings across contact
and motion conditions.

The shared analyzer applies the new defaults to future quick scans, live
recordings/previews, and cognitive-task rest summaries. Each new summary saves
an optional `opticalCalibration` snapshot (coefficients, assumed reference
concentrations, fit timestamp, and identifier) in both the raw recording JSON
and SwiftData summary JSON. Existing summaries/files are **not reanalyzed or
rewritten**, and remain on their original optical basis. Old JSON without this
optional metadata continues to decode. Historical trends can therefore span
different calibration bases; an apparent change at this update is not evidence
of a physiological change.

For flow, a Muse-to-Mendi factor fitted on the first half was 2.17, versus
5.13 on the held-out half, leaving a 58% mismatch. The user explicitly chose
the mean-and-variance display normalization described above despite this
within-recording variability, to reduce confusing systematic differences in
arbitrary units. It is not a physiological calibration and does not guarantee
matching individual recordings. No heart-rate, HRV, pulse-derived blood-oxygen,
relative MBLL, EEG, or raw-signal adjustments were applied.

## Sharing summary reports

Weekly Trends, Daily Trends (including category details), and Recording Summary have
a pinned **Send Summary Report** button above the existing bottom navigation.
The button generates a paginated, searchable PDF locally, then opens the native iOS
share sheet. Users can choose Save to Files, AirDrop, Mail, Messages, or other installed
share destinations; available choices depend on device setup. No server, recipient,
or automatic upload is involved. PDF is the export format (not a Photos image).

Weekly reports include all sessions for the selected profile, matching the app's
"Weekly" terminology rather than a calendar-week filter. The overview uses the
latest session averages, while detailed trends retain individual recording values.
Daily reports include only the selected session's scans and show the latest scan's
summary. Recording reports use the currently viewed scan, not necessarily the newest,
and include that session's brain comparisons with the selected scan highlighted.
Reports include the shared brain graphics, numeric values, paginated trend panels,
cognitive accuracy/timing results, recording timestamps/durations, saved drink-log
references, quality/analysis warnings, and the general-wellness disclaimer.
Missing values remain missing, rejected EEG has explanatory text rather than an
empty brain suggesting no activity, and non-EEG devices have no EEG panels.

Reports are rendered from explicit snapshot data rather than a screen capture, so
off-screen/scrolling content is included. Each trend row holds at most ten scans,
with smaller images and two-line date/time labels to keep the full sequence together.
Weekly PDFs use landscape US Letter pages and group recordings by local calendar
week (using the device calendar's start-of-week setting). Additional rows/weeks for
the same measurement are explicitly labeled "continued"; all saved history is retained.
Daily and recording PDFs remain portrait. Page capacities adapt to the orientation.
Reports use black text and plots on white pages with pale-gray panels for printing.
Brain graphics retain their colors but are composited into opaque, 3x-resolution
images before PDF embedding so gradient masks/overlays do not depend on a PDF
viewer's transparency support. Text and plots remain searchable/vector content.
Adjacent valid plot points use solid lines; dotted lines bridge missing readings
without inventing values or markers at missing positions. No extrapolation is drawn
before the first or after the last valid point; the report explains the line styles.
Panels, cognitive runs, recordings, and long error text paginate without a history cap.
Temporary export files have unique directories and are removed after the share sheet
closes (including cancellation); files the user saves or sends remain theirs.
Generation, sharing, and cleanup errors are displayed explicitly. Reports contain
private profile data, so users should select recipients carefully.

The iOS app icon uses the same frontal blue brain as the app, with warm-colored
frontal ROI overlays on an opaque dark background in the 1024-pixel icon asset.

## Profile recording totals and streaks

### Earned badges

Each profile earns separate badges for its daily recording streak, cognitive-test
recordings (with and without a device combined), 2-minute scans, live recordings,
consecutive days logging Brain Wave drinks, and total drink logs. Every category
uses milestones 2, 5, 10, then 20, 30, 40, and every further ten without a fixed cap.
Recording streaks count any saved recording once per local calendar day; drink
streaks count each local day once, while drink totals count every saved log.
Future-dated recordings/logs do not earn awards before their timestamp.

Awards are derived from each profile's persisted history, including older records.
The longest historical streak earns permanent awards even when the current streak
ends; retaining the underlying history retains the awards. No separate achievement
database or schema migration is required. Legacy scan-type estimates use the same
classification as the recording totals and remain explained in the profile.

Names display at most three compact, font-sized badges: the highest milestone from
each category, sorted by milestone, then newest earn date, with a stable category
tie-break. All earned awards, earn dates, category progress, and the next milestones
appear in the profile's motivational badge section. Badges recognize consistency,
not health improvement, and drink logging is not a recommended consumption target.
The review profile selector uses a selection sheet so native menu rendering cannot
drop the inline badge views.
Inline awards use outlined medal capsules with category seals and milestone numbers.
Names align left and awards align right with a minimum gap; narrow/large-text layouts
move the awards onto a separate trailing-aligned row rather than crowding the name.

### Welcome and drink branding

The welcome hero uses an edited illustration with the actual privacy-safe Live Brain
View screenshot perspective-composited onto the phone, rather than generated UI.
The clipped lettering at the upper edge is removed. The welcome and summary action
reads "Log Brain Wave Drink". Drink-profile selection includes the supplied Brain
Wave can artwork, H2 Bev attribution, and an external link to https://h2bev.com/.

Profiles show total saved recordings, aggregate recording duration, distinct calendar
days with at least one recording, and counts of live recordings, 2-minute scans, and
cognitive tests with/without a device. A cognitive task run counts as one saved recording.
Poor-quality recordings and device-free tasks still count toward totals and streaks.
Existing session-count and average-session-duration information is retained.

New recordings store an explicit `recordingKind` in JSON and an optional matching
SwiftData field. Older cognitive records are recognized by their task fields or
device-free mode. As requested, other older recordings use a **labelled estimate**:
115 through 125 seconds is classified as a 2-minute scan; other positive durations as
live. These estimates are not rewritten into the recording metadata, since live
recordings can also last two minutes. Older invalid-duration records are reported as
type unavailable.

The current streak is consecutive local calendar days ending today if recorded today,
or ending yesterday otherwise. A streak through yesterday includes a reminder to record
today to keep it alive. If neither day has a recording, the streak is zero and a message
encourages starting again. Multiple recordings on one day do not extend the streak;
calendar-day arithmetic handles month boundaries and daylight-saving changes.
The streak and its motivational message appear directly below the editable profile name.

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

SereniBrain EEG samples are decoded as signed 24-bit values and remain stored as raw ADC
units; the app has no documented conversion to microvolts. Derived EEG analysis for
SereniBrain and MUSE uses a robust local-median despiker followed by a zero-phase 1 Hz
high-pass and 35 Hz low-pass; MUSE's existing quality checks and contact thresholds remain
unchanged. The SereniBrain EEG-only quality gate retains
its strict 3,500-unit SD, 10,000-unit peak-to-peak, and 50% clean-window targets. If all
fNIRS channels pass and room-light contamination is absent, the combined-device check uses a
provisional, more tolerant 65,000-unit SD, 350,000-unit peak-to-peak, and 50% clean-window
target. These device-specific raw-unit limits are heuristics, not calibrated clinical
cutoffs; the relaxed target is not used when fNIRS is missing or fails. Raw samples are
preserved for review.
Do not change the EEG start/stop command bytes without reliable protocol evidence.

The app is intended for informational wellness and research use, not to diagnose, treat,
cure, or prevent disease.

## Build and test

### TestFlight release 1.2

Debug and Release use marketing version **1.2**, build **3**, bundle identifier
`com.huppert.NIRS-EEG`, and display name **Brain Viewer**. The existing minimum
iOS/iPadOS version remains **26.6**. Confirm that intended testers meet this requirement
before distribution; this release preparation does not lower the supported OS.

The app's `PrivacyInfo.xcprivacy` declares app-only UserDefaults access for optical
calibration settings (`CA92.1`) and app-container file metadata access (`C617.1`).
ZIPFoundation supplies its own resource-bundle manifest. Bluetooth and Local Network
purpose strings remain in the packaged app. These manifests do not replace the
privacy answers required in App Store Connect.

Create a Release archive using the shared scheme:

```sh
xcodebuild -project HydroShotApp.xcodeproj -scheme HydroShotApp \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$HOME/Library/Developer/Xcode/Archives/BrainViewer-1.2-3.xcarchive" \
  archive

xcodebuild -exportArchive \
  -archivePath "$HOME/Library/Developer/Xcode/Archives/BrainViewer-1.2-3.xcarchive" \
  -exportOptionsPlist TestFlightExportOptions.plist \
  -exportPath "$HOME/Desktop/BrainViewer-1.2-TestFlight" \
  -allowProvisioningUpdates
```

The export options perform a **local App Store Connect export**, not an upload.
They retain the configured build number. Sign into Xcode Settings > Accounts with
distribution access for the configured team. Do not reuse build 3 if it has already
been uploaded; increase the build number in both configurations and archive again.
Keep archives, signing profiles, and exported IPAs outside the repository.

For the November 4 preparation, the verified archive is in Xcode's dated
`Archives/2026-11-04/BrainViewer-1.2-3.xcarchive` directory.
Release archiving and the App Store Connect upload of **1.2 (3)** succeeded on
November 4, 2026; Apple reported that the uploaded package was processing.
Processing completion and tester availability still need confirmation in TestFlight.
The preceding app regression run passed all 67 tests; the subsequent change only
corrected the version/build metadata. The archive was built with Xcode 27.2 (27B52),
iOS 27.2 SDK. A successful upload is not Beta App Review approval.

Submission checklist:

1. In App Store Connect, use/create the app record with the same bundle identifier.
   Confirm this version/build is available for upload (a lower marketing version
   cannot replace an already published higher version).
2. Open the archive in Xcode Organizer, choose Distribute App > App Store Connect,
   and validate/upload, or upload the exported IPA using Apple's Transporter app.
3. Complete the applicable export-compliance/encryption questions accurately.
   This preparation leaves that declaration for the app owner; it does not
   automatically attest to an export-compliance answer.
4. Complete beta description, feedback contact, privacy-policy information, and
   review contact/instructions in TestFlight. State that headband features need
   supported hardware, and explain the profile-associated device-free cognitive
   path when no compatible device is detected.
5. After Apple processes the build, add it to the intended internal group.
   External testers may require Beta App Review approval. Invite testers only
   after the build is available; insert the resulting invitation in the user guide.

Suggested **What to Test** text:

> Test profile creation/selection and Bluetooth permission handling; standalone fNIRS,
> EEG, and supported combined headband connections; battery status and signal checks;
> quick scans, live recording pause/resume/save, and all four cognitive tasks. Review
> profile-specific results, quality warnings, trends, badges, and drink logs. Try PDF
> sharing and profile-only computer transfer on trusted home Wi-Fi (not guest/corporate
> Wi-Fi). Verify that missing/rejected EEG is explained rather than treated as zero.
> All physiological estimates are provisional general-wellness values, not medical
> measurements or diagnostic results.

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

Run focused app regression tests on an installed simulator or provisioned device:

```sh
xcodebuild -project HydroShotApp.xcodeproj -scheme HydroShotApp \
  -destination 'id=<simulator-or-device-UDID>' \
  -only-testing:HydroShotAppTests test
```

These tests cover EEG DC-offset handling, live ratios, adaptive color scaling, segment
alignment/validation, CSV completeness, and profile-associated recording persistence.
Persistence tests use an in-memory database and remove their synthetic recording files.
Review tests cover daily-session selection, profile isolation, and legacy calendar-day
grouping.

If a local machine's build environment encounters signing or derived-data issues, use a
fresh temporary build directory rather than modifying project signing settings.
