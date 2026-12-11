# Hardware validation checklist

This checklist answers one question: **can an iOS app send different PCM to two
headphones at once?** EffectDeck's per-headphone DSP (for example, a full-range
AirPods Pro with bass-only support from AirPods Max) is only worth building if
at least one scenario ends in `independentConfirmed` over music-quality links.

## Equipment

- iPhone running iOS 27 (record the exact build in the report notes).
- Headphone 1 and headphone 2, for example AirPods Pro 3 and AirPods Max 2, both
  charged and on current firmware. Record the firmware versions from Settings →
  Bluetooth → (i).
- For the USB-C scenarios: wired USB-C headphones or a USB-C DAC plus wired headphones.
- A second person helps, but one listener can hold one headphone to each ear in turn.

## Before you start

1. Quit EffectDeck and every other audio app. If EffectDeck's Media Device
   Extension is selected as the output, switch back to the headphones first;
   the probe must not route through EffectDeck's virtual device.
2. Set the system volume to about 30%. The tones are at -18 dBFS.
3. Install Route Probe (see README) and enter the two headphone names.

## The two tones

| Tone | Pitch | Rhythm |
|---|---|---|
| A | 330 Hz, low | one long beep every 1.5 s |
| B | 1320 Hz, high | three short beeps every 1.5 s |

For each headphone, answer each ear with A, B, A+B, or Silent. Answer exactly
what you hear; the app works out the verdict.

## Procedure

Run every scenario in this order. Stay on each one for at least 10 seconds after
you press Start, and watch the Events list for route changes.

### Audio Sharing group (both headphones on Audio Sharing)

1. Pair both headphones, then start Audio Sharing from Control Center → AirPlay
   icon → Share Audio. Confirm in Control Center that both show separate volume sliders.
2. **Audio Sharing baseline.** Expect both headphones to hear A in both ears.
   If only one plays, Audio Sharing does not carry this app's audio and every
   other Audio Sharing result is void.
3. **Audio Sharing left/right split.** If both headphones hear A on the left and
   B on the right, the system mirrors one stereo stream (`sharedStream`).
4. **Audio Sharing per-port, maximum channels.** Check the route section: does
   it list one port or two? How many channels are there in `current/max`?
5. **EffectDeck session per-port.** This uses the exact session EffectDeck's
   `AudioIO.swift` opens. Accept the microphone prompt.
6. **Multiroute with Audio Sharing.** Apple documents that multiroute disables
   A2DP. Record which ports remain (A2DP, LE, HFP, or speaker only).

### USB-C plus Bluetooth group (no Audio Sharing)

7. Stop Audio Sharing. Connect the wired USB-C headphones and one Bluetooth headphone.
8. **Multiroute USB-C + Bluetooth (discrete)**, then **(channel map)**. These
   are the most likely to produce `independentConfirmed`. Note the Bluetooth
   port type: if it is `BluetoothHFP`, the result is `independentDegraded`.
9. **Playback USB-C + Bluetooth.** This is the control. Expect a single port.

### Robustness (only if any scenario reached `independentConfirmed`)

10. Re-run the confirmed scenario and, while it plays:
    - Lock the phone for 30 seconds, then unlock.
    - Take one headphone out of its ear (automatic ear detection) and put it back.
    - Start playback in Spotify (tests `mixWithOthers`).
    - Adjust each headphone's volume separately.

    Write what happened in Notes. The Events list records route changes automatically.

## Reporting

Open Report and export, tap **Prepare export**, then share both files. The JSON
file is the machine-readable record (schema version 1). The Markdown file is a
summary table. Attach both to the EffectDeck dual-headphone issue or pull request.

## How the conclusion maps to EffectDeck work

| Conclusion | What it means for EffectDeck |
|---|---|
| `independentMusicQuality` | Build the independent routing backend and per-headphone DSP chains on the confirmed session configuration. |
| `independentDegraded` | Separation works only over HFP. Not viable for music; keep shared DSP. |
| `sharedOnly` | Keep the shared-output DSP stage. A "bass from the Max, full-range from the Pro" split is not possible natively on iOS with these routes; consider an external host (for example a Mac). |
| `notEnoughData` | Finish the procedure. |
