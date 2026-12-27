# Meter

Meter is a small native macOS menu bar app that shows your Mac's current download and upload traffic. It updates every second and uses the active network interface's byte counters. It does **not** run an internet speed test.

![Meter icon](Meter/Assets.xcassets/AppIcon.appiconset/icon_128.png)

## Features

- Live download (↓) and upload (↑) rates in the macOS menu bar.
- The details panel ranks up to three active apps or processes by combined download and upload rate every second. It uses macOS `nettop` on non-loopback interfaces while the panel is visible. Helpers in the same app bundle are grouped together. Meter and Proton processes are excluded from the ranking. Local network traffic and other VPNs may appear.
- An internet check runs every five seconds. Meter requests Apple’s HTTPS success page and tries Google’s connectivity endpoint if Apple takes more than a second or fails. If neither succeeds, Meter plays Basso once and shows Offline. A successful check re-arms the alert. Networks that block both checks may appear offline.
- Optional launch at login.
- App names and traffic measurements stay on your Mac.

Rates use decimal units: `1 KB/s = 1,000 bytes/s`, `1 MB/s = 1,000 KB/s`. The compact menu bar display abbreviates KB/s, MB/s, and GB/s as K, M, and G. Meter shows traffic handled by the active interface, which may include local network traffic. VPNs can change which interface macOS reports as primary.

## Requirements

- macOS 26 or later.
- Xcode 26 or later for building from source. The project is currently developed and tested with Xcode 27.

## Install

Download the latest Meter DMG from [Releases](https://github.com/sam-a1a/Meter/releases), open it, and drag `Meter.app` to Applications. A zip archive is also available. Open the app; its rates appear in the menu bar near the clock and Wi-Fi controls. Click the rates for a compact details panel. Meter also opens a small details window on first launch and whenever you open it again while it is running; closing that window leaves the menu bar meter active.

The downloadable build is ad hoc signed and **not notarized** because this project does not have an Apple Developer ID certificate. macOS may block a downloaded copy. Building locally in Xcode is the most reliable installation path until a notarized release is available.

## Build from source

1. Clone this repository.
2. Open `Meter.xcodeproj` in Xcode.
3. Select the `Meter` scheme and **My Mac** as the destination, then press Run.

The Xcode project is checked in. If you change `project.yml`, run `xcodegen generate` to regenerate it.

For command line verification:

```sh
xcodebuild -project Meter.xcodeproj -scheme Meter -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test
```

To create the release downloads locally, run `scripts/package.sh`. It writes a DMG, a zip, and SHA-256 checksums to `dist/`.

## How it works

Meter reads the active interface's received and sent byte totals through macOS system APIs. It divides the difference between consecutive samples by the elapsed time, then formats the result as KB/s, MB/s, or GB/s. A connection or interface change starts a fresh sample so old totals do not appear as a spike.

## Development

Work is tracked in [GitHub issues](https://github.com/sam-a1a/Meter/issues) and the [Meter development board](https://github.com/users/sam-a1a/projects/1). Changes land through pull requests, and GitHub Actions runs the build and tests.
