<p align="center">
  <img src="Resources/LoopStudyLogo.png" alt="Loop Study icon: a navy paw inside a teal circular loop" width="128" height="128">
</p>

# Loop Study

**A gentle interruption for the moments when you meant to study.**

Loop Study is a native macOS focus companion. It periodically displays a dismissible study reminder with a mascot and a short prompt, without blocking you indefinitely or monitoring what you do on your computer. Calendar protection helps it stay out of the way when you have a meeting or interview.

> This is a community release, not an official ChatGPT or OpenAI product. The public app does not ship anyone's personal mascot, calendar information, or custom study schedule.

## Quick start

### Install the app

The [Releases page](https://github.com/atypicalesper/LoopStudy/releases) is the place to find downloadable versions of Loop Study. Select the macOS disk image (`.dmg`) or ZIP for the latest release.

**Disk image:**

1. Open the downloaded `.dmg`.
2. Drag **Loop Study.app** onto the Applications shortcut.
3. Eject the disk image, then open Loop Study from Applications.
4. If macOS blocks an unsigned or unnotarized download, review the source and the [Apple guidance on opening apps safely](https://support.apple.com/en-us/102445). Only approve an app you trust. Alternatively, build from source.

**ZIP:**

1. Extract the ZIP with Finder.
2. Move **Loop Study.app** into Applications (or your personal `~/Applications` folder).
3. Open the app and complete the first-run setup.

The default builds are ad-hoc signed, not Developer ID signed or Apple-notarized. The release files therefore may trigger Gatekeeper's warning, especially the first time you open a downloaded app. You do **not** need to disable Gatekeeper system-wide. Never install a release you cannot verify.

### First-run setup

1. Launch Loop Study. Open its settings window from the menu-bar companion.
2. Set your preferred schedule, reminder wording, and how the overlay should look.
3. Open calendar protection settings. Grant the requested Calendar permission. This lets Loop Study check the timing of local Calendar events, rather than monitoring your desktop.
4. Review the calendars that macOS provides. Check that the calendars that contain your meetings and interviews are actually connected and synced, then confirm calendar coverage.
5. Preview the reminder at a time when your calendar is free. The preview is subject to the same safety check as scheduled reminders.
6. Enable the reminder schedule only once you are satisfied with the preview.

The app deliberately starts with recurring reminders disabled. You can use it without an account, subscription, or API key.

## Features

- A regular native settings window, with a menu-bar companion for quick access.
- Custom start/end hours, first reminder minute, and 15, 30, 60, 90, or 120-minute intervals, based on the Mac's local time.
- Custom reminder title and prompt, and automatic dismissal after 10, 15, 20, 30, or 45 seconds.
- Local mascot image import and an original paw mascot by default.
- Calendar-aware suppression, manual preview, one-hour snooze, pause until tomorrow, and a resume action.
- No automatic startup or recurring reminders until enabled; no forced lockdown.

## How to use it

Set a study reminder for your preferred hours, then let the companion sit in the menu bar. When a scheduled slot is due, Loop Study checks calendar availability before showing the overlay. Dismiss the overlay using its controls or wait for its timeout. Use pause/snooze before a call or whenever you need quiet time. You can disable the schedule or quit the app from its menu.

If you want a different look, use the local mascot image selection in Settings. Regular PNG, JPG, WebP and other supported images appear as static mascots. Compatible v1 (1536 × 1872) or v2 (1536 × 2288) sprite sheets animate their first six idle frames (192 × 208 pixels each), with the rest of the sheet ignored for reminders. The selected artwork is stored on your Mac; no private sprite is included in the public repository. Choose an image you have permission to use.

### The calendar safety rule

A reminder should not interrupt an interview.

By design, Loop Study suppresses reminders when calendar access is missing, calendar coverage is unconfirmed, or a protected calendar event is active or imminent. Meetings starting within 15 minutes or ending within the previous five minutes receive a buffer. When you add or remove a calendar, revisit setup and confirm coverage again.

Calendar protection cannot know about meetings that aren't in a visible, synced calendar. It also cannot guarantee that data from an external account is up to date. For unscheduled calls, meetings that are stored in a different account, or any doubt about sync, **pause Loop Study manually** before your call. It is a reminder tool, not an interview detection service.

## Privacy

Loop Study uses macOS APIs to read the event timing needed to decide whether a reminder should be suppressed. The application runs locally, does not send calendar events to a server, and does not include analytics, an account system, third-party trackers, microphone access, screen recording, activity tracking, or browser-history collection.

Preferences are managed by macOS. The app's permission can be revoked under **System Settings → Privacy & Security → Calendars**. With permission revoked, reminders are suppressed.

## Build from source

Requirements:

- macOS 14 or newer
- Xcode Command Line Tools (`xcode-select --install` if you have not installed them)
- Git

Clone the source and build locally:

```sh
git clone https://github.com/atypicalesper/LoopStudy.git
cd LoopStudy
./scripts/build.sh
```

The signed local bundle is generated at `dist/Loop Study.app`. Install for the current user:

```sh
./scripts/install.sh
```

The install script uses `~/Applications`, needs no administrator privileges, and asks before replacing an existing installation. It keeps a dated backup of that previous installation. Quit any running copy before replacing it.

The build script compiles a native Swift executable using the macOS SDK, creates an application bundle with its property list and resources, then applies and verifies a code signature. It does not require dependencies from a package registry.

### Package for distribution

```sh
ARCH=universal ./scripts/build.sh
./scripts/package.sh
```

The package script creates a ZIP, a DMG containing the app and an Applications shortcut, and a SHA-256 checksum manifest in `dist/`. To verify the archive checksums:

```sh
cd dist
shasum -a 256 -c SHA256SUMS.txt
```

The universal option compiles Arm64 and x86-64 binaries and merges them using `lipo`. To build for a single architecture, omit `ARCH` (uses your machine's architecture) or explicitly choose `arm64` or `x86_64`.

Release signing and notarization are separate processes. Developers with an Apple Developer ID may set `CODESIGN_IDENTITY` when building. This alone does not notarize the app; follow Apple's documented Developer ID and notarization procedure before distributing a notarized release.

### Tests and verification

Run the built executable's self-test, which checks scheduling and meeting-guard logic plus sprite-sheet frame extraction without opening a window or accessing calendar data:

```sh
./scripts/build.sh
"./dist/Loop Study.app/Contents/MacOS/LoopStudy" --self-test
"./dist/Loop Study.app/Contents/MacOS/LoopStudy" --ui-self-test
```

The second test creates the native settings window and checks its scheduling controls without displaying it or requesting Calendar permission.

Also test the user-facing workflow before shipping changes:

- Preview the overlay when free; verify that it can be dismissed immediately.
- Try an event in progress and another starting within 15 minutes; confirm the overlay is suppressed.
- Revoke Calendar access or change the selected calendars; verify the app fails closed.
- Pause, resume, quit, reopen, and verify the schedule stays within its configured window.
- Confirm the app doesn't show missed reminders on wake.
- Verify the build:

  ```sh
  codesign --verify --strict "./dist/Loop Study.app"
  ```

GitHub Actions has a macOS build workflow for compiling and packaging the project; each successful run can expose downloadable build artifacts. Local packages and CI artifacts are different from notarized or signed App Store releases.

## Project layout

```text
LoopStudy/
├── Sources/                 Swift application logic and UI
├── Resources/               Application bundle metadata and public resources
├── scripts/
│   ├── build.sh             Compile and sign a standalone macOS app
│   ├── install.sh           Install for the current user
│   └── package.sh           Create DMG, ZIP, and checksums
├── .github/workflows/
│   └── build.yml            macOS CI build and artifact upload
├── LICENSE
└── README.md
```

The native macOS app uses Swift and AppKit for the settings and reminder UI, EventKit for Calendar availability, and local preferences for the schedule. The schedule and calendar guard are separated from presentation so they can be tested independently. No server is required.

## Troubleshooting

**I opened Loop Study but do not see anything.** Look for its menu-bar icon and open Settings or the preview. A menu-bar application need not show a regular Dock window continuously.

**The overlay never appears.** Ensure the schedule is enabled, you are inside your selected hours, and no pause is active. Complete calendar verification, then try Preview at a free time. If access or coverage is uncertain, the app intentionally stays quiet.

**My meeting didn't suppress reminders.** Confirm the event is visible in macOS Calendar and the correct account is synced. Check your calendar coverage settings. Pause manually before calls that do not appear in your calendar.

**macOS says the app cannot be opened.** Review the signing status and the trusted-source installation guidance above. A locally built app is an alternative to downloaded ad-hoc-signed binaries.

**I need to uninstall.** Quit Loop Study, delete its application bundle from the folder you installed it in, and revoke Calendar permission in System Settings if you no longer want it to retain access. Preferences stored by macOS are separate from the app bundle; you may keep them if you plan to reinstall.

## Contribute

Ideas and improvements are welcome! Open an issue describing the behavior, platform and reproduction steps, or submit a pull request.

Please keep changes focused and run the build, self-tests and manual safety checks before submitting. Never add personal calendar details, private artwork, credentials, or telemetry to test fixtures, screenshots, or code. If proposing a feature that could interrupt a meeting, explain how the app fails safely when information is uncertain.

## License

MIT. See [LICENSE](LICENSE).
