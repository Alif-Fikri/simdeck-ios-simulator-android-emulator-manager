# SimDeck: iOS Simulator and Android Emulator Manager for macOS

A tiny menu bar app that lists every **iOS Simulator** and **Android Emulator** on your Mac, so you can boot, stop, wipe and delete them in one click. No more `xcrun simctl` or `emulator -avd` in the terminal.

## Features

- All iOS simulators (from Xcode) and Android virtual devices (AVDs) in one list
- Live status: see which devices are running, with a count in the menu bar
- Boot or shut down with one click
- iOS: erase all content and settings, delete a simulator, see its disk usage
- Android: cold boot, wipe data and boot, delete an AVD
- Reveal a device folder in Finder
- Filter by name, launch at login
- Native SwiftUI, no dependencies, no Xcode project needed to build

## Requirements

- macOS 14 or later
- Xcode (for iOS simulators) and/or the Android SDK at `~/Library/Android/sdk` (or `$ANDROID_HOME`)

## Install

```sh
git clone https://github.com/Alif-Fikri/simdeck-ios-simulator-android-emulator-manager.git
cd simdeck-ios-simulator-android-emulator-manager
./build.sh install
```

This builds the app with `swiftc` and copies it to `/Applications`. Look for the phone icon in your menu bar.

## Usage

| Action | How |
| --- | --- |
| Boot / shut down | Click the play or stop button on a row |
| More options | Right-click a row |
| Filter | Type in the search field |

`SimDeck --list` prints all devices to the terminal, which is handy for scripts.

## Related projects

- [ClipHistory](https://github.com/Alif-Fikri/cliphistory-macos-clipboard-manager): clipboard history manager for macOS
- [PortWatch](https://github.com/Alif-Fikri/portwatch-macos-port-manager): see and stop what is listening on your ports

## License

MIT
