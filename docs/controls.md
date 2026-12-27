# Controls


TV mode follows whatever you used last: touch the controller and the hints show its
buttons (Xbox or PlayStation style); type or move the mouse and they show keyboard keys.
With a mouse, click anything, click a hint to do what it says, right-click (or the
mouse's back button) to go back, and scroll to move up and down. The pointer hides while you use the controller and comes back when you move the mouse.

| Controller | Keyboard | Does |
| --- | --- | --- |
| D-pad / left stick | Arrow keys | Move (push toward the navigation bar to get to it) |
| A / ✕ | Enter, Space | Select |
| B / ○ | Esc, Backspace | Back (on a tab: to the navigation bar, then Home; in the video player: back to TV mode) |
| Y / △ | I | Details · Picking episodes to download: tick all / untick all (Ctrl+A too) |
| Start / Options | O, Menu | Options |
| LB / RB | Shift+Tab / Tab | Switch tabs (Search, Games, Home on your picture, Watch, Music) |
| LT / RT | Page Up / Page Down | Move along the tab's top row from anywhere on the tab, wrapping round: Games (All, Installed, Favorites, Source, Search, Add a game), Watch (All, TV shows, Movies, Continue watching, each plugin, Search, New / Filter), Music (Songs ... Artists, Search, Shuffle all, Now playing), Search (All, Shows, Movies ...). A kind is picked as soon as it's reached; **A** uses the others. In Settings: its tabs |
| Right stick (press) | / or Ctrl+F | Search: the tab's own (Games, Watch, Music), or the Search tab from anywhere else |
| View (⧉ / Select) | Q | Your menu: volume, sound, notifications, downloads, switch user, stats, Settings, power, desktop |
| Home / PS (tap) | Home | Your menu too (if Steam doesn't keep the button for itself) |
| Home / PS (hold) | Esc (hold) | Leave TV mode |
| X / □ | X | Watch: New (on a plugin's tab: Filter) · Adding: skip/add a find · Show page: play from the start · Keyboard: delete |
| (Search button) | / or Ctrl+F | Search the tab you're on (Games, Watch, Music; a plugin's tab searches it online) |
| | Volume keys, + / − | Volume, on every screen (mute key: mute) |

On **Now playing**: **A** the focused control, **left/right/up/down** move (left from the
controls goes to the queue, lyrics or artist), **LB/RB** switch between Up next, Lyrics
and Artist, **LT/RT** jump 10 s, **X** like. The bar at the bottom is the volume:
**left/right** quieter or louder, **A** mutes. In the queue, **X** takes a song out. On the
Music tab, **right** goes into the mini player, **≡** opens More on a song, album or
artist, **Y** pauses or resumes and **X** shuffles everything.

In a source plugin's tab in Watch, **Y** adds the show or movie to your library. On a show
from a plugin, **Y** downloads the focused episode and **≡** its whole season. A plugin's
choices for a title (Language, Subtitles ...) are buttons on its page: **A** on one picks
the next choice.

Search is a button at the top of Games, Watch and Music. Type with the on-screen keyboard
(or a real one), then move off the keyboard (or press **≡**) to reach the results; **B**
goes back to the keyboard, and **B** again closes search.

In the file picker: **A** opens or chooses, **B** goes up (or clears the search), **X**
uses the folder you're in, **Y** searches, **≡** changes the view (list/grid, sort,
hidden files, every file type, type a path), **LB/RB** go back/forward and **LT/RT** a page
up/down. **Left** goes to places and drives, **up** to the path. On a keyboard, typing
searches, **Ctrl+L** types a path, **Ctrl+H** shows hidden files, **Alt+←/→/↑** and **F5**
work as in Dolphin.

On Games, Watch and Music, **R3** (**/** on a keyboard) opens the tab's search and, on
Watch, **X** opens Filter (New on your library) from anywhere on the tab; both buttons
show theirs.

In the player: **A** pauses or plays (or skips the intro / plays the next episode while
that button is showing), **R3** (the right stick) skips the intro from anywhere (to where it
ends while **Skip intro** shows, or by your own length), **left/right** jump 10 s, and any other button brings up the
controls. **X** opens Subtitles, **Y** opens Episodes (Audio for a movie), **≡** opens
Settings, **LB/RB** go to the previous/next episode and **LT/RT** jump a minute. In a list, **A** picks and **B**
closes it. **View** (⧉ / Select) hides or shows the controls. **B** hides them too, or leaves the
video when they're hidden or it's paused. The **Volume** button (with the level under it)
opens Volume and Mute: **left/right** changes it.

### Skip intro and Skip credits

**Skip intro** shows on the left while the intro plays. In the credits, the **Up next** card
shows on the right (**Skip credits** on the last episode). Both have their own button: R3 on
a controller, S on a keyboard.

TV mode finds the times by itself, for your own files and for online episodes:

1. The video's own chapters, when it has them.
2. [IntroDB](https://introdb.app), [TheIntroDB](https://theintrodb.org),
   [SkipDB](https://skipdb.tv) and, for anime, [AniSkip](https://aniskip.com), all asked at once.
3. Listening: the opening and the ending are the same music in every episode, so it compares
   the sound of this one with the next. That takes about two seconds for files, and half a
   minute or so for online episodes, because it downloads part of both. Turn it off in
   *Settings → Watch → Find intros by listening*. It needs `chromaprint`;
   without it this step is left out, and the player's Settings say so.
4. The rest of the season, when its episodes have them at the same place.

What it finds is saved, so it's there at once the next time, and it's ordered from the surest
to the least sure: sources that agree make each other surer, and times taken on a longer or
shorter cut count for less. The surest is used. In the player's Settings, **Intro found**
and **Credits found** say where it came from and how sure it is; **left/right** tries the
others, or none.

**Intro skip** and **Credits skip**, in the same place, are per show: **Synced** (the
above), **Off**, or **Your own**, with times you set with left/right or measure (**Measure
the intro** / **Measure the credits**: press A when it starts, then again when it ends). Your
own credits are kept as time before the end, so they fit every episode. **Edit → Skips** on
a show looks for every episode at once.

### While you play

TV mode stays full screen the whole time. It shows *Starting …* until the game's window is
there, then *You're playing …*, and the game opens on top of it. When you close the game,
that screen goes away and you're back where you were.

- **Home / Guide** over a game brings that screen up. **A** (or Home again) goes back to the
  game, **B** opens TV mode with the game still running, and Home there gets you back.
- Something else open on the TV's screen can show for an instant as a game closes.

### Volume

There's one volume everywhere: your menu, the video player and the music player all
change the same one. It goes from 0 to 150%: past 100 (the mark on the bar)
the sound is boosted. The volume keys and **+ / −** change it on any screen, with a bar
at the top. It stops once at 125%, with a note that more can crackle or strain your
speakers: press louder again (while the note shows) to go on. Back under 125, it stops
there again next time.

Keyboard in the player: **Space** or **K** pause, **J/L** 10 s back/forward, **N/P** next
and previous episode, **S** skip the intro (to where it ends while **Skip intro** shows, otherwise by the
show's intro skip length), **M** mute, **+/−** volume, **C** subtitles,
**E** episodes, **H** hide/show the controls, **F** or **Esc** to leave. With a
mouse: click to pause, scroll to seek, click the bar to jump, right-click to go back.

---
[← Docs](README.md)
