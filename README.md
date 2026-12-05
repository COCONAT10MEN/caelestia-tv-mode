<div align="center">

<img src="assets/icon.svg" width="80" alt="TV Mode icon" />

# caelestia-tv-mode

[![Caelestia KDE](https://img.shields.io/badge/Caelestia_KDE-2.7.6_tested-9bd0cc?style=for-the-badge&labelColor=101418)](https://github.com/caelestia-kde/caelestia)
[![KDE Plasma](https://img.shields.io/badge/Plasma_6-1D99F3?logo=kde&logoColor=white&style=for-the-badge&labelColor=101418)](https://kde.org/plasma-desktop)
[![Version](https://img.shields.io/badge/Version-1.2.0-9bd0cc?style=for-the-badge&labelColor=101418)](metadata.json)
[![License: MIT](https://img.shields.io/badge/License-MIT-9bd0cc?style=for-the-badge&labelColor=101418)](LICENSE)

</div>

> [!NOTE]
> **✅ Tested and working on Caelestia KDE 2.7.6.**

A plugin for [Caelestia KDE](https://github.com/caelestia-kde/caelestia) that turns the screen
your TV is on into a full-screen home for the couch. You can use a controller, a keyboard
or a mouse, and it shows your games, movies, shows and apps.

- **Wakes up with the TV.** Turn on or plug in your TV and TV mode opens on it, with a
  short wake-up animation. Press **Meta+T+V** (hold Meta, press T, then V) or
  **Meta+Alt+T** to open or close it on the screen you are working on.
- **Games:** Steam (every library folder), ATLauncher instances and your own shortcuts,
  with covers, backdrops, play time and when you last played. Pick a game and TV mode
  steps aside. It comes back when the game closes.
- **Watch:** movies and shows in one place, from video files, folders of episodes or
  stream links (YouTube and anything else yt-dlp can open). Add them from the TV with
  the controller, with posters and details fetched for you if you like. Shows get their
  own page with seasons and episodes. TV mode remembers where you stopped, marks what
  you've watched and plays the next episode by itself.
- **A proper TV player:** a full-screen player built on mpv with a seek bar, ±10 s,
  previous/next, subtitles, audio tracks, speed, **Skip intro** and an **Up next** card.
  Hardware video decoding, and the video is drawn on its own so the menus never stutter.
- **Apps:** the same apps as your desktop launcher, Android apps from Waydroid included,
  sorted into Favorites, Internet, Multimedia, Games and so on. Each app says whether it
  works well with a controller. Favorites are shared with the desktop launcher, and
  you can pin apps to Home or hide them on the TV. Apps open full screen on the TV.
- **Search** across games, movies, shows and apps with an on-screen keyboard (or a
  real one), and **Settings** you can change from the couch.
- **Its own logo:** Caelestia's logo with a TV in the badge where the KDE mark usually
  is (drawn over Caelestia's logo, which itself is left untouched).
- **Colours that follow the artwork:** the whole screen takes its colours from whatever is
  in focus, using Caelestia's own colour engine.
- **Made for a controller:** Xbox, PlayStation, Switch and most other pads, with the
  right button labels. Hold **Home/PS** (or **Esc**) to leave.
- **Never takes the desktop down:** TV mode runs as its own program, separate from the
  desktop shell. If a game, a video or TV mode itself crashes or overloads, the desktop
  keeps running.

## Installation

**Requirements:** Caelestia KDE (tested on 2.7.6), `python3`, `git`, and SDL3 (`sdl3`) for controllers.

**Meta+T+V** needs [KDE Key Chords](https://github.com/COCONAT10MEN/kde-key-chords), a small
free add-on that lets KDE do two-step shortcuts. TV mode installs it for you the first time
Caelestia starts (it needs internet once) and keeps it updated. Meta+T on its own still
opens KDE's tile editor, and Meta+V on its own is still the clipboard.

For movies and shows you also need:

- `mpv`, `mpvqt`, `cmake` and `ninja`. The video player is compiled on your computer the
  first time it is needed (in the background, in a few seconds), so it always matches your
  Qt. Without them, videos still play in plain mpv.
- `ffmpeg` and `ffmpegthumbnailer` for lengths and episode thumbnails.
- `yt-dlp` for stream links.

On Arch and CachyOS:

```bash
sudo pacman -S --needed sdl3 mpv mpvqt cmake ninja extra-cmake-modules ffmpeg ffmpegthumbnailer yt-dlp
```

Grab the zip from the [latest release](https://github.com/COCONAT10MEN/caelestia-tv-mode/releases/latest), unzip it and double-click
**Install** inside.

Or paste this into Caelestia's *Settings → Plugins*:

```
https://github.com/COCONAT10MEN/caelestia-tv-mode
```

On first start, the plugin adds a **TV Mode** page to Settings and restarts the shell once.

## Setting it up

Everything is in *Settings → Display & Sound → TV Mode*:

- **TV:** which screen is your TV. Out of the box it is any HDMI screen.
- **Start when the TV is connected** and **Close when the TV is disconnected**
- **Open TV mode now** / **Close TV mode**
- **Shortcut:** Meta+Alt+T by default. You can change it right there. **Meta+T+V** always
  works too (it runs this same shortcut).
- **Colours from the artwork**, and your name for the greeting
- **Games:** Steam, extra Steam library folders, ATLauncher, and downloading missing artwork
- **Watch:** play the next episode automatically, and an optional TMDB key for posters.
  The key stays on your computer.
- **Apps:** open apps full screen, and bring back apps you hid on the TV

The same settings are inside TV mode too (the gear in the top bar, or **Start/≡** on
Home), laid out for the controller.

### Adding movies and shows

In **Watch**, choose **+ Add** (or press **X**):

1. Pick **Movie** or **Show** and type a title with the on-screen keyboard (a real
   keyboard works too, and **Paste** pastes a link you copied).
2. Choose the source: a video file, a folder of episodes, or a stream link. Episodes are
   found from names like `S01E02`, `1x02` or `Season 1` folders.
3. Optionally pick a poster and a backdrop, or leave **Fetch artwork and details** on.

On a show's page, **+ Add episodes** adds more files or links to the same show. A
show's episodes can mix local files and links.

### Controls

| Controller | Keyboard | Does |
| --- | --- | --- |
| D-pad / left stick | Arrow keys | Move |
| A / ✕ | Enter, Space | Select |
| B / ○ | Esc, Backspace | Back |
| Y / △ | I | Details |
| Start / Options | O, Menu | Options |
| LB / RB | Shift+Tab / Tab | Switch tabs |
| Home / PS (tap) | Home | Go to Home |
| Home / PS (hold) | Esc (hold) | Leave TV mode |
| X / □ | X | Watch: add · Show page: play from the start · Keyboard: delete |

In the player: **A** pauses or plays (or skips the intro while that button is showing),
**left/right** jump 10 s, and any other button brings up the controls. With the controls
up: **X** subtitles, **Y** audio track, **LB/RB** previous/next episode. **B** hides the
controls, or leaves the video when they're hidden or it's paused.

## Updating

It checks for new releases about once a day. When one is out, you get a notification
with **Update** and **Skip this one**. There is also an update badge on its row in
*Settings → Plugins*. It never updates by itself.

## Uninstalling

Remove the TV Mode page from Settings first:

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/patch.py revert ~/.config/quickshell/caelestia
```

Then remove the plugin in *Settings → Plugins* and restart the shell. To remove KDE Key
Chords too (it gives Meta+T back to the tile editor):

```bash
sh ~/.local/share/kde-key-chords/uninstall.sh
```
 Your settings, play
history and cached artwork are in `~/.config/caelestia/tv-mode.json`,
`~/.local/share/caelestia-tv-mode` and `~/.cache/caelestia-tv-mode`. Delete them too if
you don't want them.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| TV mode does not open when the TV turns on | Pick your TV in Settings → TV Mode → TV, and check "Start when the TV is connected" is on |
| The shortcut does nothing | KDE may already use it. Change it in Settings → TV Mode |
| Meta+T+V does nothing | Settings → TV Mode shows whether KDE Key Chords is running. `key-chords status` and `journalctl --user -u key-chords` say why |
| The controller does nothing | Install SDL3 (`sudo pacman -S sdl3`), then reopen TV mode |
| Videos open in plain mpv | The player couldn't be built. Install `mpvqt cmake ninja extra-cmake-modules`; the reason is in `~/.cache/caelestia-tv-mode/player-build.log` |
| A stream link can't be added | Install `yt-dlp` |
| An app is missing from Apps | Apps hidden in the desktop launcher are hidden here too. Apps you hid on the TV come back from Settings → TV Mode |
| Want to see what it is doing | `cat $XDG_RUNTIME_DIR/caelestia-tv-mode/tv.log` |

## How it works

- `main.qml` runs inside the Caelestia shell, but it stays small. It owns the shortcut,
  watches for the TV, and adds the Settings page. Caelestia has no hook for Settings
  pages, so `patch.py` inserts a clearly marked, revertible block on every shell start.
- `bin/tv-mode` starts TV mode as its own Quickshell process from `app/`.
- `bin/tv-player` builds and runs the video player (`player/`): a small C++ program using
  KDE's MpvQt, the libmpv wrapper Haruna uses. It renders the video into its own
  framebuffer and talks to TV mode over stdin/stdout, so even a stuck video can't freeze
  TV mode, let alone the desktop. TV mode reuses
  Caelestia's logo and animation files as they are, and reads the theme from Caelestia's
  colour scheme.
- Helpers in `helpers/`:
  - `library.py` reads Steam and ATLauncher.
  - `media.py` turns files, folders and links into movies and shows (ffprobe,
    ffmpegthumbnailer, yt-dlp, and TMDB when you give it a key).
  - `apps.py` shares favourites with Caelestia's launcher (`launcher.favouriteApps` in
    `shell.json`).
  - `gamepad.py` reads controllers through SDL3.
  - `windows.py` with a small KWin script puts launched games on the TV and notices when
    they close. It only touches windows TV mode launched.

## Repository layout

```
main.qml        plugin entry: shortcut, TV detection, Settings page, icon
shell/          the TV Mode page for Settings
app/            TV mode itself (a separate Quickshell config)
bin/tv-mode     open | toggle | close | running
bin/tv-player   build | run (the video player)
bin/key-chords-setup  installs/updates KDE Key Chords and adds the Meta+T+V chord
player/         the video player (C++, MpvQt)
helpers/        library and media scanners, controller input, window placement, favourites
patch.py        idempotent, revertible patcher for the Settings page
heal.py         adapts the patch to small Caelestia changes, and undoes it if anything breaks
updater/        update checks (always asks first)
```

## Credits

- [caelestia-kde](https://github.com/caelestia-kde/caelestia) by [ladybug-me](https://github.com/ladybug-me) and [0xSolanaceae](https://github.com/0xSolanaceae): the shell, logo and colour engine this builds on
- [SDL](https://libsdl.org): controller support
- [KDE Key Chords](https://github.com/COCONAT10MEN/kde-key-chords): the Meta+T+V shortcut
- [mpv](https://mpv.io), [MpvQt](https://invent.kde.org/libraries/mpvqt), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org) and [ffmpegthumbnailer](https://github.com/dirkvdb/ffmpegthumbnailer): video playback, streams and thumbnails
- [TMDB](https://www.themoviedb.org): posters and details (optional, with your own key)
- [COCONAT10MEN](https://github.com/COCONAT10MEN): this plugin

## License

MIT. See [LICENSE](LICENSE). Free for anyone to use, modify and redistribute, including
in other plugins or commercial projects. If you build on it, please credit
[COCONAT10MEN](https://github.com/COCONAT10MEN). Keeping the LICENSE file's copyright
line does that.
