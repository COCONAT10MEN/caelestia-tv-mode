<div align="center">

<img src="assets/icon.svg" width="80" alt="TV Mode icon" />

# caelestia-tv-mode

[![Caelestia KDE](https://img.shields.io/badge/Caelestia_KDE-2.7.6_tested-9bd0cc?style=for-the-badge&labelColor=101418)](https://github.com/caelestia-kde/caelestia)
[![KDE Plasma](https://img.shields.io/badge/Plasma_6-1D99F3?logo=kde&logoColor=white&style=for-the-badge&labelColor=101418)](https://kde.org/plasma-desktop)
[![Version](https://img.shields.io/badge/Version-2.0.4-9bd0cc?style=for-the-badge&labelColor=101418)](metadata.json)
[![License: MIT](https://img.shields.io/badge/License-MIT-9bd0cc?style=for-the-badge&labelColor=101418)](LICENSE)

</div>

> [!NOTE]
> **✅ Tested and working on Caelestia KDE 2.7.6.**

## What's new in 2.0

A new look from top to bottom, in Material 3 Expressive:

- **Your picture in the middle of the navigation bar.** Search, Home, Games, *you*,
  Watch, Music, Apps. Press your picture (or **Home/Guide**) and the bar itself grows up
  into your menu: volume, sound output, notifications, switch user, Settings and back to
  the desktop. The bar stays where it is.
- **Asks how you like it.** The first time you open Home, Watch, Music or a show, a small
  card asks how you'd like it to look (where the bar sits, button tips, colours, covers,
  seasons, episode names, lyrics), with a drawn example of each choice. All of it stays in
  Settings, which is now a pop-up over whatever you're doing.
- **Covers your way:** portrait, landscape, or **Mixed** (posters, and the one you're on
  opens out into its wide picture while the rest of its row slides along).
- **Seasons as tabs or one under another,** with season and episode names when a show has them.
- **A calmer player:** balanced controls, a wavy progress line while playing, a play
  button that morphs when pressed, and button badges only on play/pause and
  previous/next episode. LT/RT skip 10 s, View/Share opens Speed.
- **Mini music player:** loop, previous, play, next and a heart, a big cover with the
  lyrics over it (press the cover to turn them off), and playlists.
- **Play grows into your Steam accounts** (the same pill, just longer), with "Always use" right there.
- **Tips where they belong:** by the clock on the tabs, at the bottom on full pages. The
  top right shows your controller (and its battery), notifications and the clock.
- **Boot animation** that plays backwards on the way out, and your picture flies from
  "Who's watching?" into the bar in one motion.

**New in 2.0.4:** every season gets its own poster at the start of its episodes
(Settings → Watch → Season posters), and its own name ("Arise from the Shadow" rather
than "Season 2"). Where TMDB falls short, for example when it files an anime's second
season as more episodes of the first (Solo Leveling, My Dress-Up Darling), TV mode asks
free sources that need no account: AniList and Jikan for anime, TVmaze for everything
else. Shows already in your library catch up by themselves, and episode names you edited
stay as they are.

**New in 2.0.3:** much lighter on your PC. TV mode draws nothing while nothing on it moves
(before, the boot logo kept looping unseen, so the screen kept redrawing, even under a
game); anything that keeps moving stops while a game has the screen; and the wavy
progress line is drawn on the graphics card. It looks exactly the same. On Watch, a row
scrolled up out of sight no longer leaves its captions behind.

A plugin for [Caelestia KDE](https://github.com/caelestia-kde/caelestia) that turns the screen
your TV is on into a full-screen home for the couch. You can use a controller, a keyboard
or a mouse, and it shows your games, movies, shows and apps.

- **One navigation bar for everything,** icons only: Search, Home and Games, **your
  picture** in a big circle in the middle, then Watch, Music and Apps. **LB/RB**
  (Shift+Tab/Tab) tips sit at either end. It goes at the bottom (default), top, left or
  right (Settings → Look → Navigation bar). The current tab wears a small pill that
  slides across when you switch. Your picture opens your menu, grown out of the bar
  itself.
- **Things grow out of what you pressed:** a page grows out of its card or icon, and
  closing it shrinks the page itself back down into it. Starting a game grows its
  picture out of the Play button, tabs slide the way their icon sits on the bar, and
  your profile picture flies up from the bar into "Who's watching?" and back down.
- **Wakes up with the TV.** Turn on or plug in your TV and TV mode opens on it, with a
  short wake-up animation. Press **Meta+T+V** (hold Meta, press T, then V) or
  **Meta+Alt+T** to open or close it on the screen you are working on.
- **Games:** Steam (every library folder), ATLauncher instances and your own shortcuts,
  with covers, backdrops, play time and when you last played. Covers are the newest ones
  Steam has (event and anniversary art included), in full sharpness. Pick a game and TV mode
  steps aside. It comes back when the game closes. When Steam has an update for a game,
  its page says so ("Update available", "Updating 42%") and **Update** brings Steam up
  on the TV, on its Downloads page or the game's own page.
- **Steam accounts:** if more than one Steam account is signed in on this PC (a main and
  an alt, say), **Play** opens a small card right out of the button (a thin strip
  appears under or above it, then opens up into the accounts) asking which one,
  instead of Steam's own account picker (with one account it just starts). Picking the
  other account closes Steam and opens it again on that account, no password needed. Each profile can play on every account (the default), on one, or on
  a few you tick (then Play asks which of those).
- **Watch:** **All**, TV shows, Movies and Continue watching.
  Point it at a folder and it works out the rest: shows, seasons (including "Part 2"
  continuing a season), episode numbers, and which files are movies. It then matches
  everything with TMDB (if you add a key) and shows you what it found, with posters,
  before anything is added. Each find says how sure it is (**Sure**, **Probably**,
  **Not sure**) and why, and you can change the match, edit it or skip it.
  Set a **TV shows folder** and a **Movies folder** and anything new put there shows up
  by itself. Stream links (YouTube and anything else yt-dlp can open) work too.
  TV mode remembers where you stopped, marks what you've watched and plays the next
  episode by itself.
- **Edit anything:** title, description, cover and backdrop of any movie, show, game or
  app, a show's episodes (move, renumber, rename, remove), or a different TMDB match.
  Games and apps are only changed in TV mode: Steam, ATLauncher and your desktop
  launcher are never touched, and **Reset** undoes every edit.
- **A proper TV player, right inside TV mode** (no second window): built on mpv. Play,
  ±10 s and **previous/next episode** (showing which episode they go to) sit in the
  middle; **Episodes**, **Chapters**, **Subtitles** and **Audio** on the left; **Speed**,
  **Hide** and **Settings** on the right. Chapters are marked on the seek bar. They are only ever
  the chapters stored in the video file itself (some releases carry plain "Chapter 01,
  02 ..." markers: those come from the file too).
  - **Intro skip per show:** set how many seconds to skip (or measure it: press A when
    the intro starts and again when it ends) and a **Skip 1:30** button shows up for
    every episode of that show. **Skip intro** from chapters and **Up next** still work.
  - **Any subtitle file:** *Subtitles → Add a subtitle file…* takes SRT, ASS, VTT, SUB/IDX,
    SUP, TTML/DFXP, SBV, YouTube srv3/json3, SAMI, zipped subtitles and more; odd
    formats are converted on the fly. It is remembered for that episode.
  - **Settings, per show:** subtitle size and timing, audio timing, picture fill
    (crops black bars), plus volume (up to 150%), **night mode** (quiet parts louder,
    loud parts quieter) and a **sleep timer** (minutes or end of the episode).
  - The subtitle and audio languages you pick are remembered per show.
- **Music:** the songs in your Music folder as Songs, **Liked**, Albums and Artists.
  Music plays in the background while you browse.
  - **Details found for you:** titles, artists, albums, years and genres from the files'
    tags (or "Artist - Title" file names), covers from the files or a `cover.jpg` next to
    them, and lyrics from a `.lrc`/`.txt` with the same name or the tags. Anything still
    missing (covers, albums, timed lyrics, the artist's picture and story) is looked up
    online, for free and without an account: Deezer, iTunes, [LRCLIB](https://lrclib.net)
    and Wikipedia. Only the artist, title, album and length are sent; turn it off in
    Settings → Music.
  - **The mini player** on the Music tab: a big cover with the line being sung over it
    (press the cover to switch the lyrics off or on), seek, and loop, previous,
    play/pause, next and like. Opening the song that's playing goes full screen.
  - **Playlists:** make one from any song (≡ → Add to → New playlist), add to it, play
    it, or play just your liked songs.
  - **Now playing** (full screen): the queue on the left (jump to a song, take one out),
    timed **lyrics** that follow the song (pick a line to jump there), and the **artist**;
    the song and all its controls on the right.
  - **≡ on a song, album or artist:** Play next, Add to the queue, Like, Go to the album
    or artist.
  - If another app is playing (Namida, Spotify, a browser ...), the Music tab shows it and
    controls it too. Music pauses when a video or a game starts.
- **Profiles:** "Who's watching?" from your picture on the navigation bar. The first profile is
  you, with your KDE account's name and picture; add more for anyone else who watches.
  Each profile has its own Continue watching and history, and its own Steam account
  choice. TV mode asks who's watching each time it opens, unless you turn on
  **Don't ask again** on that screen: then it starts as the profile you pick.
- **Apps:** the same apps as your desktop launcher, Android apps from Waydroid included,
  sorted into Favorites, Internet, Multimedia, Games and so on. Each app says whether it
  works well with a controller. Favorites are shared with the desktop launcher, and
  you can pin apps to Home or hide them on the TV. Apps open full screen on the TV.
- **Search** across games, movies, shows and apps, and **Settings** you can change from
  the couch. **Button tips** can be turned off in Settings → Look. The on-screen keyboard only shows up when you're on a controller, at the
  bottom where it covers nothing; with a keyboard you just type.
- **A file picker like Dolphin, made for the couch:** your Dolphin places, drives with
  their free space, recent folders, back/forward/up and a clickable path, list or grid
  with picture and video thumbnails, sort by name/date/size/type, hidden files, search,
  type a path, and the details of what's selected. Every bit of it works with a
  controller.
- **The clock follows your desktop:** 12-hour with AM/PM or 24-hour, as set in
  Settings → Language & Region (top right). Next to it: your desktop's notifications,
  and your controller (crossed out when none is connected, with its battery when one is).
- **Its own logo:** Caelestia's logo with a TV in the badge where the KDE mark usually
  is (drawn over Caelestia's logo, which itself is left untouched).
- **Overlays own the mouse:** while something is on top (starting a game, a menu, a
  page), the mouse can't change anything behind it.
- **Colours that follow the artwork:** the whole screen takes its colours from whatever is
  in focus, using Caelestia's own colour engine.
- **Made for a controller:** Xbox, PlayStation, Switch and most other pads, with the
  right button labels. Hold **Home/PS** (or **Esc**) to leave: the key in the corner
  fills up while you hold it.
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

- `mpv`, `mpvqt`, `cmake` and `ninja`. The video part of the player is compiled on your
  computer the first time TV mode opens (in the background, in a few seconds), so it always
  matches your Qt. Until then, or without them, videos still play in plain mpv.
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
- **Sound** (in TV mode's own Settings → TV): where the sound plays while TV mode is open.
  *Same as display* (the default) uses the TV's own HDMI/DisplayPort sound, *System default*
  leaves it alone, or pick any output on this PC. Your desktop's output comes back when TV mode closes.
- **Start when the TV is connected** and **Close when the TV is disconnected**
- **Open TV mode now** / **Close TV mode**
- **Shortcut:** Meta+Alt+T by default. You can change it right there. **Meta+T+V** always
  works too (it runs this same shortcut).
- **Colours from the artwork**, and your name for the greeting
- **Games:** Steam, extra Steam library folders, ATLauncher, and downloading missing artwork
- **Watch:** a **TV shows folder** and a **Movies folder** that TV mode checks for new
  videos, playing the next episode automatically, and an optional TMDB key for posters,
  episode names and details. The key stays on your computer.
- **Music:** which folder the Music tab plays from (your Music folder unless you pick
  another), and whether missing details are looked up online.
- **Apps:** open apps full screen, and bring back apps you hid on the TV

The same settings are inside TV mode too (your picture → **Settings**, or **Start/≡** on
Home), laid out for the controller. Profiles are in TV mode itself: the picture at the
top right (or Settings → Profiles).

### Profiles and Steam accounts

Open **Who's watching?** from your picture on the navigation bar. **A** switches profile,
**Y** edits one (name, picture, colour, Steam account), and **Add profile** makes a new
one. Your own profile always uses your KDE account's name and picture.

**Who's watching?** comes up every time TV mode opens, and you have to pick someone:
**B** doesn't skip it (hold **Home/PS** or **Esc** to leave TV mode instead). Turn on **Don't ask again: always
start as the profile I pick** there, and the profile you pick next becomes the one TV mode
starts as. To be asked again, open your picture on the navigation bar and turn it off.

**Steam accounts** per profile: *All accounts* (the default; Play asks which when there
are several), only the accounts you tick (one: always that one; several: Play asks which
of those), or *Whatever Steam is signed in to*. When you pick an account that isn't the one Steam is on, TV mode closes Steam and
makes that account the one Steam signs in to, then starts the game. This works for any
account Steam remembers (signed in once with "Remember me"); the picker marks one that
would need a password. Steam's own "Ask which account to use on startup" is turned off
when TV mode switches (otherwise Steam would ask again), and if Steam still needs you
(a password, Steam Guard), its window comes up on the TV. Steam's account files are
backed up next to them (`*.tv-mode-backup`) before each switch.

### Adding movies and shows

In **Watch**, choose **New** (or press **X**) and pick **TV show**, **Movie** or
**Stream link**:

1. Choose the folder (or a single file). For a show, choose the show's own folder;
   seasons inside it are found by themselves, from folder names like `Season 2` or
   `Ben 10 Alien Force Season 1` and file names like `S01E02`, `1x02`, `E05` or `- 05`.
2. TV mode reads the names and, with a TMDB key, looks everything up. You then see what
   it found: poster, title, year, seasons ("Season 1 · 25 of 25"), and how sure it is,
   with the reasons.
3. Fix anything that's off: **Change match** (search TMDB, or keep the file names),
   **Edit**, or **Skip this**. Nothing is added until you press **≡ Add**.

**Default folders.** Set a TV shows folder and a Movies folder in Settings (on the TV or
on the desktop). Whenever TV mode is open it checks them. What it is sure about is added
straight away; anything it isn't sure about waits under **N new to check** in Watch.
Videos inside a folder called `Movies`, or with a release year and no episode number,
are treated as movies.

On a show's page, **Add episodes** adds more files to the same show, and **Edit →
Episodes and seasons** lets you fix the order by hand. Episodes you moved yourself stay
where you put them, even when the folder is checked again.

### TMDB

Posters, backdrops, episode names and descriptions come from
[TMDB](https://www.themoviedb.org) when you add your own free API key (themoviedb.org →
Settings → API). Without a key everything still works, from the file names and frames
of the videos.

<img src="app/assets/tmdb.svg" width="160" alt="TMDB logo" />

This product uses the TMDB API but is not endorsed or certified by TMDB.

### Controls

TV mode follows whatever you used last: touch the controller and the hints show its
buttons (Xbox or PlayStation style); type or move the mouse and they show keyboard keys.
With a mouse, click anything, click a hint to do what it says, right-click (or the
mouse's back button) to go back, and scroll to move up and down.

| Controller | Keyboard | Does |
| --- | --- | --- |
| D-pad / left stick | Arrow keys | Move (push toward the navigation bar to get to it) |
| A / ✕ | Enter, Space | Select |
| B / ○ | Esc, Backspace | Back (on a tab: to the navigation bar, then Home) |
| Y / △ | I | Details |
| Start / Options | O, Menu | Options |
| LB / RB | Shift+Tab / Tab | Switch tabs |
| Home / PS (tap) | Home | Go to Home |
| Home / PS (hold) | Esc (hold) | Leave TV mode |
| X / □ | X | Watch: New · Adding: skip/add a find · Show page: play from the start · Keyboard: delete |

On **Now playing**: **A** the focused control, **left/right/up/down** move (left from the
controls goes to the queue, lyrics or artist), **LB/RB** switch between Up next, Lyrics
and Artist, **LT/RT** jump 10 s, **X** like. In the queue, **X** takes a song out. On the
Music tab, **right** goes into the mini player, **≡** opens More on a song, album or
artist, **Y** pauses or resumes and **X** shuffles everything.

In the file picker: **A** opens or chooses, **B** goes up (or clears the search), **X**
uses the folder you're in, **Y** searches, **≡** changes the view (list/grid, sort,
hidden files, every file type, type a path), **LB/RB** go back/forward and **LT/RT** a page
up/down. **Left** goes to places and drives, **up** to the path. On a keyboard, typing
searches, **Ctrl+L** types a path, **Ctrl+H** shows hidden files, **Alt+←/→/↑** and **F5**
work as in Dolphin.

In the player: **A** pauses or plays (or skips the intro / plays the next episode while
that button is showing), **left/right** jump 10 s, and any other button brings up the
controls. **X** opens Subtitles, **Y** opens Episodes (Audio for a movie), **≡** opens
Settings, **LB/RB** go to the previous/next episode and **LT/RT** jump a minute. In a list, **A** picks and **B**
closes it. **B** hides the controls, or leaves the video when they're hidden or it's paused.

Keyboard in the player: **Space** or **K** pause, **J/L** 10 s back/forward, **N/P** next
and previous episode, **S** skip the intro, **M** mute, **+/−** volume, **C** subtitles,
**E** episodes, **F** or **Esc** to leave. With a
mouse: click to pause, scroll to seek, click the bar to jump, right-click to go back.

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
| Videos open in plain mpv | The player couldn't be built (or is still building on the very first open). Install `mpvqt cmake ninja extra-cmake-modules` and reopen TV mode; the reason is in `~/.cache/caelestia-tv-mode/player-qml.log` |
| A stream link can't be added | Install `yt-dlp` |
| An app is missing from Apps | Apps hidden in the desktop launcher are hidden here too. Apps you hid on the TV come back from Settings → TV Mode |
| Want to see what it is doing | `cat $XDG_RUNTIME_DIR/caelestia-tv-mode/tv.log` |

## How it works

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
  - `library.py` reads Steam and ATLauncher.
  - `scan.py` reads folders into shows, seasons, episodes and movies, matches them with
    TMDB, and builds the entries you confirmed (ffprobe, ffmpegthumbnailer).
  - `media.py` turns stream links into entries (yt-dlp).
  - `music.py` reads your music's tags, covers and lyrics (ffprobe, ffmpeg) and looks up
    what's missing (Deezer, iTunes, LRCLIB, Wikipedia), and `music_player.py` plays it in
    the background with an audio-only mpv.
  - `subs.py` gets any subtitle file ready for mpv (converting the formats mpv can't
    read).
  - `steam_accounts.py` lists the Steam accounts on this PC and switches between them.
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
bin/tv-player   build | qml | run (builds the video module; run = plain mpv fallback)
bin/key-chords-setup  installs/updates KDE Key Chords and adds the Meta+T+V chord
player/         the video module TV mode's player draws with (C++, MpvQt)
helpers/        library and media scanners, controller input, window placement, favourites
patch.py        idempotent, revertible patcher for the Settings page
heal.py         adapts the patch to small Caelestia changes, and undoes it if anything breaks
updater/        update checks (always asks first)
tools/          make-filled-font.py (rebuilds app/assets/fonts from Material Symbols)
```

## Credits

- [caelestia-kde](https://github.com/caelestia-kde/caelestia) by [ladybug-me](https://github.com/ladybug-me) and [0xSolanaceae](https://github.com/0xSolanaceae): the shell, logo and colour engine this builds on
- [SDL](https://libsdl.org): controller support
- [KDE Key Chords](https://github.com/COCONAT10MEN/kde-key-chords): the Meta+T+V shortcut
- [mpv](https://mpv.io), [MpvQt](https://invent.kde.org/libraries/mpvqt), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org) and [ffmpegthumbnailer](https://github.com/dirkvdb/ffmpegthumbnailer): video playback, streams and thumbnails
- [Material Symbols](https://fonts.google.com/icons) (Apache 2.0): the icons. TV mode ships a solid copy of the filled icons (`app/assets/fonts`, made with `tools/make-filled-font.py`) so they draw without seams
- [Deezer](https://developers.deezer.com), [iTunes Search](https://performance-partners.apple.com/search-api), [LRCLIB](https://lrclib.net) and [Wikipedia](https://www.wikipedia.org): music covers, details, lyrics and artist info (free, no account)
- [TMDB](https://www.themoviedb.org): posters and details (optional, with your own key). This product uses the TMDB API but is not endorsed or certified by TMDB.
- [AniList](https://anilist.co), [Jikan](https://jikan.moe) (MyAnimeList data) and [TVmaze](https://www.tvmaze.com) (data licensed [CC BY-SA](https://creativecommons.org/licenses/by-sa/4.0/)): season posters, season names and episode names that TMDB doesn't have (free, no account)
- [COCONAT10MEN](https://github.com/COCONAT10MEN): this plugin

## License

MIT. See [LICENSE](LICENSE). Free for anyone to use, modify and redistribute, including
in other plugins or commercial projects. If you build on it, please credit
[COCONAT10MEN](https://github.com/COCONAT10MEN). Keeping the LICENSE file's copyright
line does that.
