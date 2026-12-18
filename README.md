# IMSLP Lite (iOS 12+ `arm64`)

An ultra-lightweight, native Objective-C **IMSLP (Petrucci Music Library)** client built specifically for legacy 64-bit iOS / iPadOS devices (such as iPad mini 2/3, iPad Air 1, and iPhone 5s/6 stuck on iOS 12).

> **Disclaimer:** This is an **unofficial, open-source community client** and is not affiliated with or endorsed by IMSLP / Petrucci Music Library. It uses IMSLP's public MediaWiki API for browsing and IMSLP's official web download page for downloading scores.

---

## Why IMSLP Lite?

- The legacy official IMSLP app for iOS 12 relied on an older backend server (`app0.imslp.org:8043`) that is no longer online and exceeds memory limits on 1 GB RAM devices.
- Browsing `imslp.org` in Safari on iOS 12 is slow and heavy due to outdated WebKit performance.
- **IMSLP Lite** is written in pure **Objective-C + UIKit + CoreGraphics (`CGPDFDocument`)** with zero Swift runtime or third-party frameworks — **~180 KB IPA** and **~15 MB RAM** in use.

---

## Features

- **Instant, zero-latency sheet music reader (built for musicians):**
  - Custom `CGPDFDocument` sliding-window pre-renderer that pre-renders adjacent pages (`N+1`, `N+2`, `N-1`) into GPU-native bitmaps on a background queue.
  - **0 ms page turns** on edge taps with no blur or double-tap delay while playing.
  - Pinch-to-zoom, fit-to-screen, and distraction-free full-screen mode.
- **Fast, lightweight search:** Searches IMSLP's MediaWiki API with title-similarity ranking and browses composers & works smoothly without freezing older chips (A7/A8).
- **Offline score library:** Downloaded PDFs are stored locally on the device for instant offline access at rehearsals and concerts.
- **Minimalist dark UI:** Easy on the eyes on a music stand.

---

## Compatibility

- **Minimum OS:** **iOS / iPadOS 12.0 or later (`arm64` / 64-bit)**
- **Supported Devices** *(covers all 64-bit Apple devices on iOS 12+)*:
  - **iPad:** iPad Air (1st gen), iPad Air 2, iPad mini 2, iPad mini 3, iPad mini 4, iPad (5th gen+), all iPad Pro models *(ideal for Air 1 / mini 2 / mini 3 stuck on iOS 12)*
  - **iPhone:** iPhone 5s, 6, 6 Plus, 6s, 6s Plus, SE (1st gen), 7/7 Plus, 8/8 Plus, X and newer *(ideal for 5s / 6 / 6 Plus stuck on iOS 12)*
  - **iPod touch:** 6th gen and 7th gen

*(Does not support 32-bit `armv7`/`armv7s` devices such as iPhone 5/5c, iPad 4, or iPad mini 1, nor devices running iOS 11 or earlier.)*

---

## Installation

Download `IMSLPLite_v1.0_iOS12_arm64.ipa` from the **[Releases](../../releases)** page and install it using any standard method:

- **Jailbroken iOS 12 (with AppSync Unified):** Install directly via **Filza**, or via **Sideloadly** (*Advanced Options → Signing Mode → Normal Install*).
- **Non-jailbroken / standard sideloading:** Install with **Sideloadly** or **AltStore** using your Apple ID.
- **iOS 14–17 (with TrollStore):** Install directly via **TrollStore**.

---

## Building from Source

This repository includes a GitHub Actions macOS workflow (`.github/workflows/build.yml`) that compiles the Objective-C sources directly with `xcrun -sdk iphoneos clang -arch arm64 -miphoneos-version-min=12.0`, runs a live parser self-test against IMSLP, signs ad-hoc, and outputs `IMSLPLite_v1.0_iOS12_arm64.ipa`.

---

## License

MIT License — see [LICENSE](LICENSE).
