# Troubleshooting


| Problem | Fix |
| --- | --- |
| TV mode does not open when the TV turns on | Pick your TV in Settings → TV Mode → TV, and check "Start when the TV is connected" is on |
| The shortcut does nothing | KDE may already use it. Change it in Settings → TV Mode |
| Meta+T+V does nothing | Settings → TV Mode shows whether KDE Key Chords is running. `key-chords status` and `journalctl --user -u key-chords` say why |
| The controller does nothing | Install SDL3 (`sudo pacman -S sdl3`), then reopen TV mode |
| Videos open in plain mpv | The player couldn't be built (or is still building on the very first open). Install `mpvqt cmake ninja extra-cmake-modules` and reopen TV mode; the reason is in `~/.cache/caelestia-tv-mode/player-qml.log` |
| A plugin's video won't play | The player says why. Check the plugin's message, then try again. If it says it took too long, the site may be slow or down |
| An app is missing from Home | Home shows the apps you pinned and the ones you used last. Apps hidden in the desktop launcher are hidden here too. Apps you hid on the TV come back from Settings → TV Mode |
| Want to see what it is doing | `cat $XDG_RUNTIME_DIR/caelestia-tv-mode/tv.log` |

---
[← Docs](README.md)
