# EffectDeck Route Probe

A small iOS test app that finds out whether an app can send **different audio to
two headphones at once** on iOS. This decides whether
[EffectDeck](https://github.com/satomasahiro2005/EffectDeck) can run separate
DSP chains per headphone (for example AirPods Pro 3 full-range plus AirPods Max 2
as supplementary bass), or only one shared chain.

The probe plays two easily distinguished tones (A: low, one long beep; B: high,
three short beeps). It assigns them to hardware output channels per output port
under several `AVAudioSession` configurations: Audio Sharing, multiroute,
USB-C plus Bluetooth, and the exact session EffectDeck opens. You report what
each ear of each headphone hears. The app records the route, channel
ownership, sample rate, latency and route-change events, gives each run a
verdict, and exports a JSON and Markdown report.

## Why a separate app

EffectDeck's main app opens an ordinary `AVAudioSession`
(`.playAndRecord`, `[.defaultToSpeaker, .mixWithOthers, .allowBluetoothA2DP]`
in `Sources/EffeTuneLive/Audio/AudioIO.swift`). Its Media Device Extension
entitlement is an empty array specifically so the session is not rejected with
`'!pla'`. Routing behaviour measured by a standalone app therefore applies to
EffectDeck's output path. The probe needs no extension, App Group or
EffectDeck checkout, and it does not risk regressions in EffectDeck.

## Layout

| Path | Contents |
|---|---|
| `Sources/RouteProbeCore` | Portable Swift: test signals, channel plans, scenario list, verdict rules, report model. No AVFoundation. |
| `Tests/RouteProbeCoreTests` | Unit tests for the core (run on Linux or macOS). |
| `App/` | iOS app (SwiftUI, AVAudioSession, AVAudioEngine) and its XcodeGen `project.yml`. |
| `docs/HARDWARE_CHECKLIST.md` | Step-by-step test procedure and how to read the results. |

## Build and run on an iPhone

Requires a Mac with Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
cd App
xcodegen generate
open RouteProbe.xcodeproj
```

Select the RouteProbe target, set your signing team (or edit
`DEVELOPMENT_TEAM` and `PRODUCT_BUNDLE_IDENTIFIER` in `App/project.yml`), pick
your iPhone and run. A free personal team is enough; no special entitlements are used.

Then follow [`docs/HARDWARE_CHECKLIST.md`](docs/HARDWARE_CHECKLIST.md).

## Core tests

```bash
swift test
```

## What a verdict means

| Verdict | Meaning |
|---|---|
| Independent output confirmed | Two distinct output ports, a per-port plan, and each headphone heard only its own tone. |
| Shared (mirrored) stream | Both headphones heard exactly the same thing in each ear. |
| Single output port | The route exposed one port, so per-port separation could not be attempted. |
| Only one headphone played / No audio | As stated. |
| Session configuration failed | `setCategory`, `setActive` or the engine threw; the error and its four-character code are recorded. |
| Inconclusive | Missing answers, or answers that don't match the plan. |

The report's overall conclusion is `independentMusicQuality` only if a
confirmed run used no Bluetooth HFP port. HFP is narrowband mono and is not
usable for music.

## Status and limits

- The core package builds and its tests pass with Swift 6.2.1 on Linux.
- The iOS app layer (`App/Sources`) has **not been compiled against the iOS SDK**
  yet: there is no Mac in the environment it was written in. Expect possible small
  SDK fixes on the first Xcode build.
- Engine output channels are assumed to be each port's channels concatenated in
  `currentRoute.outputs` order. The listening test is what verifies this; the
  report records the plan basis (`channelDescriptions`, `evenSplitFallback`, `singlePort`).
- Detection is by ear. Automatic detection with a measurement microphone is a possible next step.
