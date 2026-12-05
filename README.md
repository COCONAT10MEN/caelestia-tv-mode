<div align="center">

<img src="assets/icon.svg" width="80" alt="TV Mode icon" />

# caelestia-tv-mode

[![Caelestia KDE](https://img.shields.io/badge/Caelestia_KDE-2.7.6_tested-9bd0cc?style=for-the-badge&labelColor=101418)](https://github.com/caelestia-kde/caelestia)
[![KDE Plasma](https://img.shields.io/badge/Plasma_6-1D99F3?logo=kde&logoColor=white&style=for-the-badge&labelColor=101418)](https://kde.org/plasma-desktop)
[![Version](https://img.shields.io/badge/Version-1.0.0-9bd0cc?style=for-the-badge&labelColor=101418)](metadata.json)
[![License: MIT](https://img.shields.io/badge/License-MIT-9bd0cc?style=for-the-badge&labelColor=101418)](LICENSE)

</div>

> [!NOTE]
> **✅ Tested and working on Caelestia KDE 2.7.6.**

A plugin for [Caelestia KDE](https://github.com/caelestia-kde/caelestia) that turns the screen
your TV is on into a full-screen home for the couch. You can use a controller, a keyboard
or a mouse, and it shows your games, movies, shows and apps.

- **Wakes up with the TV.** Turn on or plug in your TV and TV mode opens on it, with a
  short wake-up animation. Press **Meta+Alt+T** to open or close it on the screen you
  are working on.
- **Games:** Steam (every library folder), ATLauncher instances and your own shortcuts,
  with covers, backdrops, play time and when you last played. Pick a game and TV mode
  steps aside. It comes back when the game closes.
- **Colours that follow the artwork:** the whole screen takes its colours from whatever is
  in focus, using Caelestia's own colour engine.
- **Made for a controller:** Xbox, PlayStation, Switch and most other pads, with the
  right button labels. Hold **Home/PS** (or **Esc**) to leave.
- **Never takes the desktop down:** TV mode runs as its own program, separate from the
  desktop shell. If a game, a video or TV mode itself crashes or overloads, the desktop
  keeps running.

Movies, shows, the video player and the Apps tab are coming in the next versions.

## Installation

**Requirements:** Caelestia KDE (tested on 2.7.6), `python3`, and SDL3 (`sdl3`) for controllers.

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
- **Shortcut:** Meta+Alt+T by default. You can change it right there.
- **Colours from the artwork**, and your name for the greeting
- **Games:** Steam, extra Steam library folders, ATLauncher, and downloading missing artwork
- **Watch:** play the next episode automatically, and an optional TMDB key for posters.
  The key stays on your computer.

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

## Updating

It checks for new releases about once a day. When one is out, you get a notification
with **Update** and **Skip this one**. There is also an update badge on its row in
*Settings → Plugins*. It never updates by itself.

## Uninstalling

Remove the TV Mode page from Settings first:

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/patch.py revert ~/.config/quickshell/caelestia
```

Then remove the plugin in *Settings → Plugins* and restart the shell. Your settings, play
history and cached artwork are in `~/.config/caelestia/tv-mode.json`,
`~/.local/share/caelestia-tv-mode` and `~/.cache/caelestia-tv-mode`. Delete them too if
you don't want them.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| TV mode does not open when the TV turns on | Pick your TV in Settings → TV Mode → TV, and check "Start when the TV is connected" is on |
| The shortcut does nothing | KDE may already use it. Change it in Settings → TV Mode |
| The controller does nothing | Install SDL3 (`sudo pacman -S sdl3`), then reopen TV mode |
| Want to see what it is doing | `cat $XDG_RUNTIME_DIR/caelestia-tv-mode/tv.log` |

## How it works

- `main.qml` runs inside the Caelestia shell, but it stays small. It owns the shortcut,
  watches for the TV, and adds the Settings page. Caelestia has no hook for Settings
  pages, so `patch.py` inserts a clearly marked, revertible block on every shell start.
- `bin/tv-mode` starts TV mode as its own Quickshell process from `app/`. TV mode reuses
  Caelestia's logo and animation files as they are, and reads the theme from Caelestia's
  colour scheme.
- Helpers in `helpers/`:
  - `library.py` reads Steam and ATLauncher.
  - `gamepad.py` reads controllers through SDL3.
  - `windows.py` with a small KWin script puts launched games on the TV and notices when
    they close. It only touches windows TV mode launched.

## Repository layout

```
main.qml        plugin entry: shortcut, TV detection, Settings page, icon
shell/          the TV Mode page for Settings
app/            TV mode itself (a separate Quickshell config)
bin/tv-mode     open | toggle | close | running
helpers/        library scanner, controller input, window placement
patch.py        idempotent, revertible patcher for the Settings page
heal.py         adapts the patch to small Caelestia changes, and undoes it if anything breaks
updater/        update checks (always asks first)
```

## Credits

- [caelestia-kde](https://github.com/caelestia-kde/caelestia) by [ladybug-me](https://github.com/ladybug-me) and [0xSolanaceae](https://github.com/0xSolanaceae): the shell, logo and colour engine this builds on
- [SDL](https://libsdl.org): controller support
- [COCONAT10MEN](https://github.com/COCONAT10MEN): this plugin

## License

MIT. See [LICENSE](LICENSE). Free for anyone to use, modify and redistribute, including
in other plugins or commercial projects. If you build on it, please credit
[COCONAT10MEN](https://github.com/COCONAT10MEN). Keeping the LICENSE file's copyright
line does that.
