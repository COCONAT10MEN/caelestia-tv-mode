# How it works


- `main.qml` runs inside the Caelestia shell, but it stays small. It owns the shortcut,
  watches for the TV, and adds the Settings page. Caelestia has no hook for Settings
  pages, so `patch.py` inserts a clearly marked, revertible block on every shell start.
- `bin/tv-mode` starts TV mode as its own Quickshell process from `app/`.
- `bin/tv-player` builds the video part of the player (`player/`): a small QML module in
  C++ using KDE's MpvQt, the libmpv wrapper Haruna uses. It draws the video inside TV
  mode's own window (`app/ui/PlayerPage.qml` is the player), and it is still all in TV
  mode's separate process, so even a stuck video can't touch the desktop. TV mode reuses
  Caelestia's logo and animation files as they are, and reads the theme from Caelestia's
  colour scheme.
- Helpers in `helpers/`:
  - `library.py` reads Steam (and non-Steam games added to it) and ATLauncher; with the
    Steam Web API key, every game your accounts own.
  - `steam.py` fills a Steam game's page (achievements, screenshots, the Proton version,
    the store's trailers and screenshots, news, the Deck rating), your friends who are
    online and your wishlist. Store and news need no key; the key reaches it in its
    environment, never on a command line.
  - `scan.py` reads folders into shows, seasons, episodes and movies, matches them with
    TMDB, and builds the entries you confirmed (ffprobe, ffmpegthumbnailer).
  - `skips.py` finds intros and credits: it asks IntroDB, TheIntroDB, SkipDB and AniSkip,
    compares the sound of two episodes (fpcalc, numpy), and ranks what comes back.
  - `media.py` turns stream links into entries (yt-dlp). Old ones still play; new online
    shows and movies come from source plugins.
  - `sources.py` runs [source plugins](source-plugins.md): their lists, shows, movies and
    streams (checked, with time limits and a saved copy for offline), downloads (ffmpeg
    for HLS/DASH), installing and removing them, and the online lookup for their details.
  - `music.py` reads your music's tags, covers and lyrics (ffprobe, ffmpeg) and looks up
    what's missing (Deezer, iTunes, LRCLIB, Wikipedia), and `music_player.py` plays it in
    the background with an audio-only mpv.
  - `subs.py` gets any subtitle file ready for mpv (converting the formats mpv can't
    read).
  - `steam_accounts.py` lists the Steam accounts on this PC and switches between them.
  - `gamepad.py` reads controllers through SDL3.
  - `windows.py` with a small KWin script puts launched games on the TV and notices when
    they close. It only touches windows TV mode launched.

## Repository layout

```
main.qml        plugin entry: shortcut, TV detection, Settings page, icon
shell/          the TV Mode page for Settings
app/            TV mode itself (a separate Quickshell config)
bin/tv-mode     open | toggle | close | running
bin/tv-player   build | qml | run (builds the video module; run = plain mpv fallback)
bin/key-chords-setup  installs/updates KDE Key Chords and adds the Meta+T+V chord
player/         the video module TV mode's player draws with (C++, MpvQt)
helpers/        library and media scanners, controller input, window placement, favourites
patch.py        idempotent, revertible patcher for the Settings page
heal.py         adapts the patch to small Caelestia changes, and undoes it if anything breaks
updater/        update checks (always asks first)
tools/          make-filled-font.py (rebuilds app/assets/fonts from Material Symbols), make-sounds.py, test-link.mjs (checks Home Link's QR code and merging)
```

---
[← Docs](README.md)
