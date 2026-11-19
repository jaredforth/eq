# EQ

Minimal macOS global equalizer: five peaking bands (60/230/910/3600/14000 Hz, ±12 dB, Q=1), Bypass and Reset. Applies to all system audio only while the app is running.

## Layout
- `Eq/Filter.swift` (pure logic: `Equalizer`, RBJ peaking biquads), `Eq/Eq.swift` (app, `Tap`, `Model`, `EqView`) and `Eq/Logo.swift` (fader icon art, shared with `tools/main.swift`, which renders the icon). No Xcode project, no deps. `build.sh` compiles with `swiftc` into `build/Eq.app` (hand-written Info.plist, ad-hoc `codesign`).

## Decisions
- No virtual driver: `Tap` makes a global Core Audio process tap (`CATapDescription`, `.muted`) plus a private aggregate device (tap + default output) and runs the EQ in its IOProc. Needs macOS 14.2 and `NSAudioCaptureUsageDescription` (in `build.sh`).
- The default-output-device listener restarts the tap, so switching headphones/AirPods keeps working.
- Assumes interleaved float32 buffers (what the tap and built-in outputs give); only the first two channels are filtered.
- Gains are saved in `UserDefaults` (`gains`). Fixed Q and bands; add controls only if needed.
- Signing: ad-hoc by default, so macOS re-asks for audio capture after every rebuild. `SIGN_ID="<identity>" ./build.sh` signs with a stable identity and the permission sticks.
- The tap stays silent if created before the permission prompt is answered, so `restartIfSilent` (on app activation and at 1.5/4/8/15 s after launch, only if `Equalizer.heard` is false) recreates it.
- Not notarized; add an Xcode project only if you need distribution.
- Audio path is not covered by tests (needs real hardware and permission); `Filter.swift` is.

## Build
`./build.sh && open build/Eq.app`

## Test
`./test.sh` compiles `Eq/Filter.swift` with `tools/test/main.swift` (band gains, flat, bypass, channel padding).
