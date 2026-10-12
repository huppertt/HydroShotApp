# MendiSereniBrainKit

Swift package containing the CoreBluetooth clients and signal-quality estimators for the Mendi
NIRS and Mendi-SereniBrain NIRS/EEG headsets.

## Use from an app

Add this package as a local Swift package dependency and link the `MendiSereniBrainKit` product.
Import it in Swift source:

```swift
import MendiSereniBrainKit

let nirs = MendiManager.shared
let eeg = EEGManager.shared
```

The managers start scanning when their CoreBluetooth central managers become powered on.
`MendiManager` publishes three channels of NIRS data, raw/ambient samples, connection status,
and the session baseline. `EEGManager` publishes SereniBrain EEG/accelerometer samples, battery,
and connection status. Call `startCollection()` and `stopCollection()` around an acquisition.

`NIRSQualityEstimator` and `EEGQualityEstimator` expose the existing Mendi/SereniBrain
10-second signal-quality criteria. Bluetooth permission text must be supplied by the consuming
app's Info.plist.
