# scglow

A personal music player for Windows, built with Flutter. Listen to local files or sign in to SoundCloud.

> **Unofficial.** scglow is not affiliated with, endorsed by, or connected to SoundCloud. It uses SoundCloud's public web endpoints the way the website does, and they may change at any time.

![Likes, dark](docs/screenshots/likes_dark.png)

| | |
|---|---|
| ![Likes, light](docs/screenshots/likes_light.png) | ![Track panel, dark](docs/screenshots/panel_dark.png) |
| ![Queue, light](docs/screenshots/queue_light.png) | |

## Features

### Mini-player and listening tools

- Right-click the scglow tray icon for artwork, playback controls, seeking, volume, likes and a preview of the next track. Click the queue row to open Queue. The mouse wheel adjusts volume in 5% steps.
- Click the pin to keep the mini-player above other windows and drag the scglow logo to move it. Press Esc with the mini-player focused or click × to dismiss it. The quotes toggle Desktop Lyrics. The moon starts a 30-minute timer or cancels an active timer.
- **Ctrl+Shift+T** opens the sleep timer. Set 1–120 minutes or pause at the end of the current track, even with repeat enabled. The countdown continues during pauses. Changing tracks cancels the end-of-track option. Switching sources or closing the app clears the timer.
- **Ctrl+K** searches commands, music and playlists. Use ↑, ↓ and Enter to select a result. The icons beside a track put it next or at the end of the queue. Library search and the command palette try the other English/Russian keyboard layout if the original search has no matches.
- Queue shows the total duration of upcoming tracks with known lengths. Remove an individual entry with × and use Undo to restore it. Save queue creates a local playlist from the current and upcoming tracks.
- Open **Listening stats** from Home, History or Ctrl+K. Compare 7 and 30 days, hover over bars for daily counts, or play your most frequent tracks. Counts come from the last 1,000 locally recorded track starts. They do not measure listening time.
- When the main player has keyboard focus, ↑ and ↓ adjust volume in 5% steps, ← and → seek by five seconds and Space toggles playback.

### Glow Experience

- Open **Settings → Glow Studio** to preview the Classic, Cinema and Orbit scenes. Adjust Focus dimming, adjacent covers, visualizer height and the controls timeout. Set the timeout to 0 to keep controls visible.
- Save a named look in **Profiles**. Select a name to apply it, or use the icons to rename, update or delete it. Quick save and older JSON profiles still work.
- The account menu also offers the command palette, sleep timer and saved moments.
- **Ctrl+M** bookmarks the current position. Click the bookmark above the seek bar or use **Ctrl+Shift+M** to revisit or remove a moment. Moments stay with the current library even if you clear listening history.
- **Ctrl+Shift+L** toggles Desktop Lyrics for this session. Drag the always-on-top window to move it. Click × to close. Without timed lyrics, the window displays the artist and track title. Adjust the text size in Glow Studio.
- In Focus, the toolbar switches between Wave, Halo and Off. The visualizer reads the playback level of scglow's Windows audio session on the default output device. If the meter is unavailable, it can use a SoundCloud waveform. Animation pauses when the window loses focus, playback stops or reduced motion is enabled.

### Library and playback

- Choose **Local music** on the sign-in screen to get started without an account. Click the scglow logo or open **Settings → Appearance → Music services** to switch sources. Switching stops playback. Each source has its own queue, likes, history and saved playlists. The last selected source opens on startup.
- Select **Add folder** to scan subfolders for MP3, FLAC, WAV, OGG, Opus, M4A, AAC, WMA and AIFF files. Metadata support varies by format. Removing a folder leaves the audio on disk. Tracks are identified by path, so moving files can break playlist references.
- In **Music services**, check the track count for each folder. A warning indicates an inaccessible folder or an incomplete scan. Reconnect the drive and choose **Rescan**. During the same session, scglow reuses tags for unchanged files and keeps the current list visible while scanning.
- Local music uses embedded artwork or cover.jpg, folder.jpg and cover.png in the same directory. Put a UTF-8 .lrc or .txt file next to the song with the same base name to display lyrics in Focus.
- Export Likes or a playlist as M3U, CSV or JSON. Exports can contain absolute file paths or public SoundCloud links. No audio or account credentials are exported. Import from **Music services** and review missing or repeated entries before saving. Matching uses the current library only. Add the relevant folders or load your SoundCloud library first.
- For CSV, use comma-separated columns titled `title,artist,location`. For JSON, use an array of objects with the same fields. A matching location takes precedence over a unique title and artist. UTF-8 M3U and M3U8 support paths relative to the playlist.

- Home brings together the current track, pinned playlists, recently played music, artists and recommendations. Likes remains the default start page. Turn on **Start on Home** in Settings to change it.
- Press Ctrl+F to search your library as you type. Press Enter to search the active source for tracks, artists or playlists. SoundCloud mode also accepts public SoundCloud links.
- Create and organise local playlists in **My playlists**. Pin favourites, group playlists in folders or save tracks from a SoundCloud playlist. Open **Reorder tracks** to drag tracks into place and pick a track's artwork for the playlist cover. Edits stay on this computer and leave the SoundCloud originals intact.
- Use Ctrl+click to select individual tracks or Shift+click to select a range, then add the selection to a playlist or the queue. Smart mixes update from likes and listening history.
- History stores up to 1,000 plays and 10 recent search terms locally per account. Pause recording or clear both from **Home → History**.

- Settings (gear or Ctrl+,) includes English and Russian, a live appearance preview, eight presets, HEX accent and background colors, glass, motion and accessibility options. Changes save automatically. Undo changes restores the state from when Settings opened.
- Export JSON writes the current look to a dated file in Documents. To import, copy its text and choose Paste JSON. Profiles contain interface preferences only.
- Alt+Left and Alt+Right or the mouse navigation buttons restore the previous or next page, including the active section and search.
- Sign in with your SoundCloud account; your likes and playlists load from a local cache, then refresh quietly in the background.
- Fast search and sorting across likes; like and unlike tracks.
- Play queue with drag-to-reorder, shuffle and repeat; resumes where you left off.
- Track side panel with the queue, related tracks and timed comments.
- Focus mode: click the cover in the player or double-click a track in a list. After 3 seconds without pointer activity, the player slides away and the main cover takes centre stage. Move the pointer to bring the player back. Click the main cover or press Esc to exit Focus. With the track panel open, Esc closes the panel first. Space plays or pauses, and ←/→ seek 5 seconds.
- Lyrics in Focus: click the quotation marks beside Repeat to open Focus with lyrics. The button is available when the current track matches [LRCLIB](https://lrclib.net/). Lyrics can follow words or lines, or appear as plain text. Click a timed line to seek. The lookup uses the current track title, artist and duration.
- Track panel: click an empty spot of the player or the track title to open or close it (in Focus the panel opens beside the cover, which glides to the middle of the free area). The panel slides in without re-laying out the window, so it stays smooth on large screens.
- Glass UI in dark and light themes. The current cover is shown as a soft blurred backdrop that can pulse to the beat (based on the track's waveform).
- Windows integration: media keys and the system media overlay, previous / play-pause / next buttons in the taskbar preview, a tray icon, and a single running instance.

## Install

Get `scglow-setup-<version>.exe` from [Releases](https://github.com/ravenpupsik/scglow/releases) and run it (Windows 10/11, x64). It installs for your user only, without admin rights, into `%LOCALAPPDATA%\Programs\scglow`, adds a Start menu shortcut (a desktop shortcut is optional) and an entry in Windows Settings > Apps for uninstalling. If the Microsoft Edge WebView2 Runtime (needed for sign-in) is missing, setup downloads and installs it.

Updates: account menu > Check for updates downloads the new setup, checks its SHA-256 and installs it silently, then restarts scglow.

Your sign-in, settings and cache live in `%APPDATA%\scglow`, not in the program folder, so they survive updates and reinstalls. Uninstalling asks whether to delete them (default: keep).

A portable `scglow-windows-<version>.zip` is still attached for older versions of the app. A portable copy of 1.6.5 or newer moves itself to the installer once: on start it downloads the setup of the latest release, installs it and starts the installed copy. Setup also points existing scglow shortcuts at the installed copy. The old folder can be deleted afterwards.

## Publishing a release

Commit all release sources before building. Check `git status --short` and tag the exact commit used for the build. For the original 1.8.0+46 sources use commit `2a0faaf` (the historical tag contains only the version and dependency updates).

Requirements: everything under [Build](#build), plus [Inno Setup 6.3+](https://jrsoftware.org/isdl.php).

```powershell
powershell -ExecutionPolicy Bypass -File .\tool\build_release.ps1
```

This runs `flutter build windows --release`, compiles `installer\installer.iss` with the version from `pubspec.yaml` (keep `lib/core/app_version.dart` in sync), and writes to `dist\`: `scglow-setup-<version>.exe`, `scglow-windows-<version>.zip` and a `.sha256` file for each. Create a GitHub Release tagged `v<version>` and attach all four. The in-app updater reads the latest release, prefers the setup over the zip, prefers the asset's SHA-256 `digest` when GitHub provides one, and otherwise uses the `.sha256` file. A release without a checksum is refused.

The installer's `AppId` (in `installer\installer.iss`) must never change, or new versions install next to the old one. Do not change `CompanyName` or `ProductName` in `windows\runner\Runner.rc` either: they decide the `%APPDATA%` data folder.

The MSVC runtime (`msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`) is copied next to `scglow.exe` by the CMake install step, so no VC++ Redistributable is needed.

## Build

The available providers are local files and SoundCloud. The optional `tool/probe_musickit.ps1` smoke test checks that Apple's MusicKit JS v3 loads in a separate WebView2 profile after a Windows build. It does not authenticate or play music. Apple Music, Spotify and Yandex Music accounts are not connected in this build.

Requirements: Windows 10/11, the [Flutter SDK](https://docs.flutter.dev/get-started/install/windows/desktop) (stable) with Visual Studio's "Desktop development with C++" workload.

```powershell
flutter pub get
flutter build windows
```

The app is written to `build\windows\x64\runner\Release\scglow.exe`.

If `flutter pub get` fails with "requires symlink support", either turn on Windows Developer Mode (`start ms-settings:developers`) or link the plugins with junctions after every `pub get`:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\link_plugins.ps1
```

The WebView plugin needs `nuget.exe` on the `PATH` during the build.

## Tests

```powershell
flutter test                                  # offline unit and widget tests
flutter test --run-skipped --tags live        # network checks against public SoundCloud pages
```

The preview tests render screenshots to `build/previews` (set `PREVIEW_OUT` to change it).

## How it talks to SoundCloud

- The public web `client_id` is read at runtime from soundcloud.com's script bundles and cached locally; nothing is hard-coded.
- Your sign-in token is kept in encrypted local storage (flutter_secure_storage) and is only sent to SoundCloud.
- A small diagnostic log (`%TEMP%\scglow.log`) records request paths and status codes only, never tokens, query strings or headers.

## License

[MIT](LICENSE) © 2026 tennesyst
