# Installing, updating and removing

## Installation

**Requirements:** Caelestia KDE (tested on 2.8.0), `python3`, `git`, and SDL3 (`sdl3`) for controllers.

**Meta+T+V** needs [KDE Key Chords](https://github.com/COCONAT10MEN/kde-key-chords), a small
free add-on that lets KDE do two-step shortcuts. TV mode installs it for you the first time
Caelestia starts (it needs internet once) and keeps it updated. Meta+T on its own still
opens KDE's tile editor, and Meta+V on its own is still the clipboard.

TV mode checks for these programs, and the ones below, when it opens. If any is missing it says
what doesn't work without it and installs it with one press (your system asks for your password).
**Not now** leaves it for later: *Settings → Install what's missing* in TV mode.

For movies and shows you also need:

- `mpv`, `mpvqt`, `cmake` and `ninja`. The video part of the player is compiled on your
  computer the first time TV mode opens (in the background, in a few seconds), so it always
  matches your Qt. Until then, or without them, videos still play in plain mpv.
- `ffmpeg` and `ffmpegthumbnailer` for lengths and episode thumbnails.
- `yt-dlp` for web videos (stream links you added before, and plugins that hand over a web page).
- `chromaprint` for [finding intros and credits by listening](controls.md#skip-intro-and-skip-credits).

To install them yourself on Arch and CachyOS:

```bash
sudo pacman -S --needed sdl3 python-gobject gcc mpv mpvqt cmake ninja extra-cmake-modules ffmpeg ffmpegthumbnailer yt-dlp chromaprint
```

Grab the zip from the [latest release](https://github.com/COCONAT10MEN/caelestia-tv-mode/releases/latest), unzip it and double-click
**Install** inside.

Or paste this into Caelestia's *Settings → Plugins*:

```
https://github.com/COCONAT10MEN/caelestia-tv-mode
```

On first start, the plugin adds a **TV Mode** page to Settings and restarts the shell once.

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

---
[← Docs](README.md)
