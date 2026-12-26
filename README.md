# PhoneMirror Pro for Windows and Mac

**Developed by [DreamsAppDev](https://dreamsappdev.com)**

Mirror and control your Android phone on your Windows PC or Mac over WiFi. Built for
YouTube, Shorts/Reels and tutorial recording: one persistent control
window, switch between mirror and recording without reopening the tool.

## Features

- First open auto-downloads and installs required tools with progress
- Pair a new phone by **QR code** or pairing code, right inside the app
- Or use a **USB cable**: turn on USB debugging, plug in the cable, press Refresh and select the phone. No pairing needed, and the phone charges while mirroring
- Connect by IP:port, phone list with Refresh
- Mirror modes: Battery Save (phone screen off), Normal, Full Screen
- Record: YouTube 16:9, YouTube + Mic, Shorts 9:16, Shorts + Mic,
  Tutorial + Mic (tap indicators), record-only (no window)
- Screenshot and phone back camera on the Mac
- STOP saves the recording properly and shows the file name and size
- Recordings: Movies/Videos `PhoneMirror` folder - Screenshots: `Desktop/PhoneMirror-Shots`

Mic recordings use the phone microphone, so keep the phone nearby.

## System requirements

- **Windows:** Windows 10 or 11. Use the x64 download for most PCs, ia32 for very old 32-bit PCs, arm64 for ARM laptops. Windows 7 and 8 are not supported.
- **Mac:** macOS 11 (Big Sur) or newer, Intel and Apple Silicon both supported by one universal app.
- **Phone:** Android 11 or newer for Wireless debugging; older Android works with a USB cable.

## Requirements

- Windows 10/11 (64-bit) or Mac (Apple Silicon or Intel)
- Android phone with Wireless debugging (Developer options), or USB debugging for cable use
- Phone and computer on the same WiFi (not needed with a USB cable)

## Install

Download the ready app from the GitHub **Releases** page:

- Windows: `PhoneMirror Pro` portable `.exe`, just double-click it.
  Windows may show an "unknown publisher" warning the first time
  because the app is not code-signed. Click **More info > Run anyway**.
- Mac: unzip and open `PhoneMirror Pro.app`. If macOS blocks it,
  right-click the app and choose **Open**.

The first time the app opens, it checks for its required tools. If they
are missing, a setup window downloads the official
[scrcpy](https://github.com/Genymobile/scrcpy) release (which includes
adb) from GitHub with a progress bar, verifies its checksum, installs
it, and then opens the main window by itself. No manual setup. This
happens only once.

## Build from source

One codebase (`app/`, Electron) builds both Windows and Mac versions.
GitHub Actions (`.github/workflows/build.yml`) builds both on every
version tag. Locally:

```bash
cd app
npm install
npm start          # run it
npm run dist:win   # Windows portable exe
npm run dist:mac   # Mac app zip
```


## Pair your phone

- **QR code:** click **Pair QR Code** in the app, then on the phone go to
  Developer options > Wireless debugging > **Pair device with QR code**
  and scan the QR shown on the computer.
- **Pairing code:** click **Pair Code Se** and enter the pairing
  IP:port and 6-digit code from **Pair device with pairing code**, plus
  the connect IP:port from the main Wireless debugging screen.
  The pairing port and the connect port are different.

## Notes

- Unlock the phone first, otherwise the mirror is black.
- Secure Folder and PIN screens stay black. That is Samsung security.
- On some Xiaomi phones, enable **USB debugging (Security settings)**
  in Developer options if clicks from the computer do not work.

## License

MIT. See [LICENSE](LICENSE).

PhoneMirror Pro is a friendly front end for the open-source
[scrcpy](https://github.com/Genymobile/scrcpy) project (Apache-2.0).
scrcpy and adb are downloaded from their official sources at install
time and are not bundled in this repo.

---

Developed by **DreamsAppDev** - websites, apps and tools:
[dreamsappdev.com](https://dreamsappdev.com)

PhoneMirror Pro is an independent project by DreamsAppDev. It is not
affiliated with or endorsed by scrcpy, Genymobile or Google. Official
scrcpy: https://github.com/Genymobile/scrcpy. Android is a trademark of
Google LLC.
