# Setting it up

Everything is in *Settings → Display & Sound → TV Mode*:

- **TV:** which screen is your TV. Out of the box it is any HDMI screen.
- **Sound** (in TV mode's own Settings → TV): where the sound plays while TV mode is open.
  *Same as display* (the default) uses the TV's own HDMI/DisplayPort sound, *System default*
  leaves it alone, or pick any output on this PC. It switches the whole PC's output the
  moment TV mode opens (games, Steam and everything else play there too) and puts your
  desktop's output back the moment it closes (or, after a crash, when the desktop starts).
- **Start when the TV is connected** and **Close when the TV is disconnected**
- **Open TV mode now** / **Close TV mode**
- **Shortcut:** Meta+Alt+T by default. You can change it right there. **Meta+T+V** always
  works too (it runs this same shortcut).
- **Colours from the artwork**, and your name for the greeting
- **Games:** Steam, extra Steam library folders, ATLauncher, downloading missing artwork,
  and an optional Steam Web API key for friends, every game you own and every achievement
  ([how to get one](steam-key.md))
- **Watch:** a **TV shows folder** and a **Movies folder** that TV mode checks for new
  videos, playing the next episode automatically, and an optional TMDB key for posters,
  episode names and details ([how to get one](tmdb-key.md)). The key stays on your computer.
  Downloads from source plugins go to **Downloads go to**.
- **Plugins:** official ones you can add, and the ones you added yourself (online
  libraries, each with its own tab in Watch)
  ([what they are, and how to make one](source-plugins.md))
- **Music:** which folder the Music tab plays from (your Music folder unless you pick
  another), and whether missing details are looked up online.
- **Search:** the layout and covers of the search each tab opens

The same settings are inside TV mode too (your picture → **Settings**, or **Start/≡** on
Home), laid out for the controller in tabs: **LB / RB** switch tab, or go up from the
first setting to the tabs. Profiles are in TV mode itself: the picture at the top right
(or Settings → Profiles).

## Profiles and Steam accounts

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

## Adding movies and shows

In **Watch**, choose **New** (or press **X**) and pick **TV show** or **Movie**:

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

**From online.** Shows and movies from a site or a server come in through
[source plugins](source-plugins.md): each one is a tab in Watch, and you can add what you
like from it to your library or download it.

## Your menu: downloads and power

**Downloads** (in your menu, with a count when something is going) is laid out like
Steam's. On top, what's downloading now: its picture fills the card, with its size so
far and in all, speed and time left (**X** stops it, press twice). Under it, **Up next**:
the rest of the queue in the order it'll go (one at a time), plus the games Steam is
installing or updating. **A** makes one next, **X** removes it, and **A** on a failed one tries
again. Then **Completed** (the
last 100, kept between sessions), with each one's size and where it was saved: **A**
removes one, **X** clears the list (press twice). A note pops up in the corner when a
download or a game update is done. Leaving TV mode while its own downloads are going asks
first: keep downloading in the background (TV mode hides, the desktop works as usual, and
it closes by itself when they're done; opening TV mode again brings it back), stay, or
stop them and leave. Steam's downloads carry on either way. While something is downloading, an icon with the
count sits by the clock; clicking it opens the page.

**Steam's downloads** are controlled from here too: **A** pauses or resumes the game
downloading, or makes a waiting one next; **X** takes it out of Steam's queue (press twice
while it downloads). Only one thing downloads at a time: while an episode or movie
downloads, Steam waits in Up next and carries on after. To do this, TV mode drops an empty
`.cef-enable-remote-debugging` file in Steam's folder, the same switch Decky Loader uses,
and Steam reads it when it starts: the first time, **A** on a Steam game offers to restart
Steam (press twice). While Steam runs, that lets programs on this PC (never other
computers) talk to Steam. Don't want that? Turn off **Settings → Games → Control Steam's
downloads**: the file goes away, and **A** on a Steam game opens Steam's own Downloads page.

To download, press **Download** on a show or movie from a plugin: the menu opens right
out of the button, for the whole show, a season, or the episodes you tick.

**Power**: **left/right** picks Sleep, Restart or Shut down, **A** does it. Restart and
Shut down ask for a second press.

## Sound effects

Moving, picking and going back make Caelestia's own sounds (from your installed shell,
so they match the desktop); notes like a finished download are silent (a buzz on the
controller), and while TV mode is on screen Caelestia's own notifications are held quiet
too (no chime or pop-up on the desktop; they show in TV mode), without touching your Do
Not Disturb. Switching tabs, opening your menu, changing the volume,
warnings and errors have sounds of their own in the same style, and so do TV mode
starting (with the logo), picking a profile and closing. They never play over a video or
a game. Settings → TV → **Sound effects** turns them off.

The controller vibrates along: a light tick as you move, a firmer one as you pick, and a
buzz that grows while you hold Home until it lets go to the desktop. It never buzzes
during a game. Settings → TV → **Controller vibration** turns it off.

## Screensaver and sleeping

After 10 minutes with nothing pressed the screen goes black and the Caelestia logo
drifts around it, changing colour each time it hits an edge. Any button, key or the
mouse wakes it, and that press does nothing else. It never starts over a video or a game.
Settings → TV → **Screensaver** sets the time (or Never).

**Sleep when idle** (off unless you set it) puts the PC to sleep once the screensaver has
run that long, but not while music is playing or something is downloading.

## Starting with a controller

Two settings in Settings → TV (also in Caelestia's own Settings → TV mode), both off
unless you turn them on:

- **Start when a controller turns on**: opens TV mode on the TV, if it's connected.
- **Controller's logo button opens TV mode**: the Xbox / PS button opens it, on the TV if
  it's connected, otherwise on the screen you're on. Steam takes that button for itself
  while it's running: in Steam, go to Settings → Controller and turn off **Guide button
  focuses Steam**. TV mode doesn't change Steam's settings for you.

## What's new

The first time TV mode opens after an update, a card shows what's new in it. It shows
once per version.

## The tour

The first time TV mode opens, it walks you through each tab with the real thing behind
it, and asks how you'd like things to look as it gets there (where the bar sits, covers,
seasons, lyrics and so on). **B** skips it. You can take it again any time: Settings →
Look → **Take the tour**.

## Layouts

Watch, Games and search each have two layouts, set apart in Settings:

- **Cozy:** laid out like Home, the focused item's details on top and a row of covers
  along the bottom. On Games, up and down go from row to row (Recently played, Steam,
  Wishlist ...). In search the bar sits in the middle with the keyboard under it.
- **Compact:** a grid of covers beside a details panel. **Details side** (Settings → Look)
  puts that panel on the left or the right for all three; in search the bar sits on top
  of it.

Covers can be portrait, landscape or mixed (posters, the focused one opening out into
its landscape picture), with a separate choice for each tab, Home included. Each tab asks the first
time you open it.

## Where the artwork and names come from

- **Games:** Steam's own artwork, plus Steam's store for covers it hasn't cached.
- **Shows and movies:** [TMDB](https://www.themoviedb.org) first, with your own free key
  ([how to get one](tmdb-key.md)). Whatever TMDB doesn't have, or gets wrong, comes from
  [AniList](https://anilist.co), [Jikan](https://jikan.moe) (MyAnimeList) and
  [TVmaze](https://www.tvmaze.com) instead: the whole show if TMDB can't find it, or just
  the missing season posters, season names, episode names, descriptions and episode
  pictures. They're only used when the show clearly matches (same name, same year, the
  right number of episodes); if it's a close call nothing is guessed. Without any of them,
  names come from the files and pictures from the videos.
- **Music:** your files' own tags and covers first, then Deezer, iTunes, LRCLIB (lyrics)
  and Wikipedia (artist info) for what's missing. No key, and you can turn it off.

### Editing a show or movie

A show's or movie's page → **Edit** → **Edit details**. What you change shows in the preview
on the left. Every field says where it came from (TMDB, AniList, TVmaze, the plugin, the
video), or has a lock and **You** once you've changed it: what you change stays when details
are brought up to date, and **X** takes your change back.

- **Details:** title, year, description and genres.
- **Artwork:** the cover, the backdrop and a poster for each season. Each opens every
  picture TMDB, AniList and TVmaze have, with where it's from, its size and its language, and
  buttons above to see only one source, language or season (**LT/RT**). **Your own picture** is first.
- **Match:** what it was matched with, and how to fix it.
- **Episodes:** season names, and each episode's title and description.
- **Skips:** the intros and credits found so far
  ([how that works](controls.md#skip-intro-and-skip-credits)).

A season without a poster of its own shows the show's picture, blurred, with the season's
number.

### When it got the wrong one

**Edit → Fix match**: write the name and pick the right one from what TMDB, AniList and TVmaze
have, each with how well it fits. If you have one season of a show that has several, it then
asks which season it is.

Some sites and folders list each season as a show of its own, like *Beyblade Burst
Evolution*, which is season 2 of *Beyblade Burst*. TV mode recognises those and uses that
season's names, pictures and skip times. For one that's already in your library with the
wrong season it only suggests it: the page says so, and **Edit** has the button to take it.

### Combining and separating shows

**Edit → Combine or separate** on a show's page:

- **Combine with another show:** the two become one in Watch, a season after another, like
  *Beyblade Burst* and *Beyblade Burst Evolution*. Seasons of the same show keep their real
  numbers; another show's follow on. The earlier one gives the name and pictures, which you
  can change. You can combine more than two, and local files with online shows.
- **Each season keeps its own look:** on an episode of Beyblade Burst Evolution the background
  is Evolution's. TV mode finds one by itself when it can. **Edit → Artwork** changes any
  season's poster and backdrop.
- **Separate:** a show you combined, or one season of any show, gets its own place in Watch.

Only how they're shown changes. Files stay where they are, online shows keep getting their
new episodes, where you stopped is kept, and you can go back at any time. An episode can't be
moved from one combined show's season into another's.

### A trailer and an intro

**Edit → Videos** gives a show or movie a trailer, an intro (its opening), or both. Type a
link or choose a video on your PC; each gets its own button beside Play. Pages like YouTube's
work when `yt-dlp` is installed. A source plugin can send them too, and yours is used instead
of the plugin's. Shows you combined keep theirs apart: the button starts with the one of the
season you're at. Watching one never counts as something you watched.

### Match percentages

When you add videos, each show or movie gets a match percentage: how sure TV mode is that
it found the right one. **Change match** lists everything it found for that name, so you can
pick the right one even when TV mode wasn't sure. It works without a TMDB key too.

### Profiles, PINs and moving your settings

A profile can have a 4-digit PIN (*edit the profile → PIN*). It's typed on TV mode's own number pad with the D-pad or number keys, and kept as a salted hash in your KDE Wallet (in a file only you can read if the wallet isn't open), so no wallet window ever pops up.

*Settings → Export settings* saves your choices to `tv-mode-settings.json` in a folder you pick, and *Import settings* loads one back. Your TMDB and Steam keys and this PC's screen and sound output are left out.

---
[← Docs](README.md)
