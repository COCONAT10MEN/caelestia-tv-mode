<div align="center">

<picture>
  <source media="(prefers-color-scheme: light)" srcset="assets/icon-light.svg" />
  <img src="assets/icon.svg" width="120" alt="Caelestia TV" />
</picture>

# caelestia-tv-mode

[![Caelestia KDE](https://img.shields.io/badge/Caelestia_KDE-3.0.0_tested-9bd0cc?style=for-the-badge&labelColor=101418)](https://github.com/caelestia-kde/caelestia)
[![KDE Plasma](https://img.shields.io/badge/Plasma_6-1D99F3?logo=kde&logoColor=white&style=for-the-badge&labelColor=101418)](https://kde.org/plasma-desktop)
[![Version](https://img.shields.io/badge/Version-3.5.2-9bd0cc?style=for-the-badge&labelColor=101418)](metadata.json)
[![License: MIT](https://img.shields.io/badge/License-MIT-9bd0cc?style=for-the-badge&labelColor=101418)](LICENSE)

</div>

> [!NOTE]
> **✅ Tested and working on Caelestia KDE 3.0.0.** On 2.8 or older? Use [v3.2.0](https://github.com/COCONAT10MEN/caelestia-tv-mode/releases/tag/v3.2.0).

Turns the desktop into a TV when you plug one in. Games, shows, movies and music,
all on one screen you can drive with a controller from the couch. It's a plugin for
[Caelestia KDE](https://github.com/caelestia-kde/caelestia) and runs as its own program,
so nothing it does can take your desktop down.

## See it

<!-- Showcase video: replace the next line with the YouTube link. -->
**▶ Showcase video:** *coming soon on YouTube*

Everything below is TV mode **3.5** as it looks and works right now.

<table>
<tr>
<td width="50%"><img src="assets/screenshots/home.jpg" alt="Home" /><br /><sub>Home</sub></td>
<td width="50%"><img src="assets/screenshots/games.jpg" alt="Games" /><br /><sub>Games</sub></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/game-page.jpg" alt="A Steam game's page" /><br /><sub>A Steam game's page</sub></td>
<td width="50%"><img src="assets/screenshots/game-extras.jpg" alt="Screenshots, news and patch notes" /><br /><sub>Screenshots, news and patch notes</sub></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/watch.jpg" alt="Watch" /><br /><sub>Watch</sub></td>
<td width="50%"><img src="assets/screenshots/show.jpg" alt="Two shows combined, each season with its own background" /><br /><sub>Two shows combined, each season with its own background</sub></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/edit.jpg" alt="Edit: every picture, and where it's from" /><br /><sub>Edit: every picture, and where it's from</sub></td>
<td width="50%"><img src="assets/screenshots/player.jpg" alt="The player" /><br /><sub>The player</sub></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/search.jpg" alt="Search" /><br /><sub>Search</sub></td>
<td width="50%"><img src="assets/screenshots/playing.jpg" alt="Behind your game while you play" /><br /><sub>Behind your game while you play</sub></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/music.jpg" alt="Now playing" /><br /><sub>Now playing</sub></td>
<td width="50%"><img src="assets/screenshots/menu.jpg" alt="Your menu" /><br /><sub>Your menu</sub></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/stats.jpg" alt="Stats" /><br /><sub>Stats</sub></td>
<td width="50%"><img src="assets/screenshots/recap.jpg" alt="Your year's recap" /><br /><sub>Your year's recap</sub></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/profiles.jpg" alt="Profiles" /><br /><sub>Profiles</sub></td>
<td width="50%"><img src="assets/screenshots/settings.jpg" alt="Settings" /><br /><sub>Settings</sub></td>
</tr>
</table>

## What it does

- **Everything in one place.** Steam (any of your accounts), ATLauncher, your own
  shortcuts, your shows and movies, and your music.
- **Steam, properly.** Each game's page has your achievements, trailers that play right
  there, your screenshots, the store's, news and patch notes, the Steam Deck rating and
  the Proton version, plus controller layout, verify and uninstall. Your wishlist shows
  in Games with sale prices, and non-Steam games you added to Steam come along. With a
  free [Steam Web API key](docs/steam-key.md) you also get friends playing on Home and
  every game you own.
- **A proper home for your videos.** Point it at a folder and new episodes show up by
  themselves, with posters, a poster for each season, episode names, and where you left
  off. If it isn't sure what something is, it shows you every match it found with a
  percentage, and you pick. Plays them in its own player, subtitles and all.
- **Online libraries, as plugins.** A [source plugin](docs/source-plugins.md) adds a site
  or a server of your own as a tab in Watch: open anything on it, play it, add it to your
  library, search it, or download a whole show, a season or the episodes you pick (tick
  all, untick the ones you have), at the resolution you pick. A plugin can bring its own
  icon, settings, rows for its tab like Home, filters and sort orders (movies or shows, a
  language ...) and per-title choices (a language, a version). Add one from its git link
  and update it from Settings.
  Making one is a small program and a `source.json`; the docs walk you through it.
- **Music with lyrics.** Your library by album and artist, synced lyrics, a mini player
  that stays with you.
- **One volume, up to 200%.** The same volume in your menu, the video player and the
  music player, boosted past 100 like VLC. The volume keys (and + / −) work on every
  screen with a bar that pops up, and past 125% it checks with you once first.
- **Skips intros and credits by itself.** For your files and online episodes alike: it asks
  four databases, listens for the music episodes share when they don't know, and uses the
  surest. [How it works](docs/controls.md#skip-intro-and-skip-credits).
- **Edit anything.** Names, descriptions, seasons, episodes, and any cover, backdrop or
  season poster from TMDB, AniList and TVmaze or your own, each with where it came from.
  Wrong show or wrong season? Write the name and [pick the right one](docs/setup.md#when-it-got-the-wrong-one).
- **Combine shows, or separate them.** Two shows as one, a season after another, or a
  season as its own show, and [back again](docs/setup.md#combining-and-separating-shows) whenever you like.
  The background follows the season you're on.
- **Trailers and intros.** Give any show or movie its own, from a link or a file, or let its
  [plugin](docs/source-plugins.md) send them. They play right beside Play.
- **Downloads, like Steam's.** Your menu → Downloads: what's downloading now with its
  size, speed and time left, what's up next (move one up or remove it), the games Steam is
  installing or updating (pause, resume, reorder or remove them too), one at a time, and
  what finished, with where it went. A note pops up when one
  is done.
- **Sound effects and vibration.** Caelestia's own clicks as you move, pick and go back,
  plus a few more in the same style: a start-up chime with the logo, one for picking a
  profile, one for closing, and for tabs, your menu, volume and warnings. The controller
  buzzes along, growing as you hold Home. Each has its own switch in Settings; no sounds
  over a video or a game, no buzzing during a game.
- **Power, a screensaver, and sleep.** Sleep, restart or shut down from your menu. Leave
  it alone and the Caelestia logo drifts around the screen like an old DVD player, and if
  you like, the PC goes to sleep after a while.
- **Starts with your controller (optional).** Turning a controller on, or pressing its
  Xbox / PS button, opens TV mode.
- **Search everything, or one tab.** The Search tab on the left of the bar looks through
  everything at once: games, shows, movies, episodes, seasons, music, and the plugins
  that can search online. Games, Watch and Music also have their own Search button: it
  grows over the tab and only takes over once you type, the first match already picked.
  On a plugin's tab it searches that plugin online. Episodes always show as wide frames.
- **Your picture is Home.** Resting on it shows Home; pressing it opens your menu.
- **Your layout.** Watch, Games and search each pick Cozy (laid out like Home) or Compact (a grid), with
  the details on the left or the right and covers in portrait, landscape or mixed.
- **Profiles.** Everyone gets their own history, Continue watching, Steam account and
  stats.
- **Your year, in numbers.** Stats on what you watch, hear and play, kept on your
  computer only, and a recap every December.
- **Made for a controller.** Xbox or PlayStation, the button hints follow whatever you
  touched last. Bumpers switch tabs, triggers move along a tab's top row (Movies,
  Albums, Source, Search, New ...) from anywhere on it, the right stick searches. Keyboard and mouse work too.
- **Looks the way you want.** Material 3 Expressive, colours from the artwork, and a
  short tour on first start that asks how you like things.
- **Light.** It sits at zero CPU when you're not doing anything, so an old laptop or a
  small mini PC is plenty.

## Install

Needs Caelestia KDE 3.0.0 or newer, `python3`, `git` and `sdl3`. For videos you'll also
want `mpv mpvqt cmake ninja extra-cmake-modules ffmpeg ffmpegthumbnailer yt-dlp`, and
`chromaprint python-numpy` to find intros by listening. On Arch and CachyOS:

```bash
sudo pacman -S --needed sdl3 mpv mpvqt cmake ninja extra-cmake-modules ffmpeg ffmpegthumbnailer yt-dlp chromaprint python-numpy
```

Then grab the zip from the [latest release](https://github.com/COCONAT10MEN/caelestia-tv-mode/releases/latest),
unzip it and double-click **Install**. Or paste this into Caelestia's *Settings → Plugins*:

```
https://github.com/COCONAT10MEN/caelestia-tv-mode
```

Open it with **Meta+Alt+T** (or **Meta+T+V**), or have it open by itself when your TV connects. More in
[Installing](docs/install.md) and [Setting it up](docs/setup.md).

## Uninstall

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/patch.py revert ~/.config/quickshell/caelestia
```

Then remove it in *Settings → Plugins* and restart the shell. What else you can clean up
is in [the docs](docs/install.md#uninstalling).

## Docs

[Setting it up](docs/setup.md) · [TMDB key](docs/tmdb-key.md) · [Steam key](docs/steam-key.md) · [Controls](docs/controls.md) ·
[Stats and recap](docs/stats.md) · [Troubleshooting](docs/troubleshooting.md) ·
[How it works](docs/how-it-works.md)

What's new in each version is in the [releases](https://github.com/COCONAT10MEN/caelestia-tv-mode/releases).

## Credits

- [caelestia-kde](https://github.com/caelestia-kde/caelestia) by [ladybug-me](https://github.com/ladybug-me) and [0xSolanaceae](https://github.com/0xSolanaceae): the shell, logo and colour engine this builds on
- [SDL](https://libsdl.org): controller support
- [KDE Key Chords](https://github.com/COCONAT10MEN/kde-key-chords): the Meta+T+V shortcut
- [mpv](https://mpv.io), [MpvQt](https://invent.kde.org/libraries/mpvqt), [yt-dlp](https://github.com/yt-dlp/yt-dlp), [FFmpeg](https://ffmpeg.org) and [ffmpegthumbnailer](https://github.com/dirkvdb/ffmpegthumbnailer): video playback, streams and thumbnails
- [Material Symbols](https://fonts.google.com/icons) (Apache 2.0): the icons. TV mode ships a solid copy of the filled icons (`app/assets/fonts`, made with `tools/make-filled-font.py`) so they draw without seams
- [Deezer](https://developers.deezer.com), [iTunes Search](https://performance-partners.apple.com/search-api), [LRCLIB](https://lrclib.net) and [Wikipedia](https://www.wikipedia.org): music covers, details, lyrics and artist info (free, no account)
- [TMDB](https://www.themoviedb.org): posters and details (optional, with your own key). This product uses the TMDB API but is not endorsed or certified by TMDB.
- [AniList](https://anilist.co), [Jikan](https://jikan.moe) (MyAnimeList data) and [TVmaze](https://www.tvmaze.com) (data licensed [CC BY-SA](https://creativecommons.org/licenses/by-sa/4.0/)): whatever TMDB doesn't have, or everything when there's no TMDB key (free, no account)
- [IntroDB](https://introdb.app), [TheIntroDB](https://theintrodb.org), [SkipDB](https://skipdb.tv) (data licensed [ODbL](https://opendatacommons.org/licenses/odbl/1-0/)) and [AniSkip](https://aniskip.com): where intros and credits are (free, no account)
- [anime-lists](https://github.com/Fribb/anime-lists) by Fribb: which season of a show an anime is
- [Chromaprint](https://acoustid.org/chromaprint) and [NumPy](https://numpy.org): finding intros by listening
- [COCONAT10MEN](https://github.com/COCONAT10MEN): this plugin

## License

MIT. See [LICENSE](LICENSE). Free for anyone to use, modify and redistribute, including
in other plugins or commercial projects. If you build on it, please credit
[COCONAT10MEN](https://github.com/COCONAT10MEN). Keeping the LICENSE file's copyright
line does that.
