<p align="center"><img src="assets/icon.png" width="128" alt="EQ logo"></p>

# EQ

EQ is a minimal macOS global equalizer. Five bands (60 Hz, 230 Hz, 910 Hz, 3.6 kHz, 14 kHz, ±12 dB) applied to all system audio while the app is open. Quit it and your audio goes back to normal.

## How it works

A Core Audio process tap captures everything the system plays (and mutes the original), the five filters run on it, and the result plays on the current output device. No driver to install. Needs macOS 14.2 or later.

## Build

Needs the Xcode Command Line Tools only.

```sh
./build.sh && open build/Eq.app
```

The app is unsigned (ad-hoc) and built locally. It asks for audio capture access on first launch.

## Test

```sh
./test.sh
```

## License

[GPL-3.0](LICENSE)
