# Stats and the yearly recap

TV mode keeps count of what you watch, listen to and play, so it can show you your
stats and a recap of your year. It's all on your computer. Nothing is sent anywhere,
there's no account, and each profile has its own.

## Where to find it

Your picture → **Stats**. Pick a year (or All time) with left and right:

- how long you spent watching, listening, playing, and in TV mode at all
- your top shows, movies, songs, artists and games
- a few fun facts, like your biggest day or the movie you keep coming back to
- your game libraries, all time: Steam's and ATLauncher's own play time for every game

## The recap

Every December, the year's recap is ready. TV mode offers it on Home (once a day until
you've seen it), and it's always in Stats, for this year and the years before. It goes
through your year one card at a time: total time, top show, top movie, song of the year,
top artist, top game, your biggest day, and everything on one card at the end.

Don't want the reminder? Settings → Profile → **Recap in December**.

## What's counted

- **Videos:** how far each video actually played, so pausing, skipping ahead or leaving
  it on the menu doesn't count. Episodes started and movies finished.
- **Music:** time per song and artist. A song counts as a play after 30 seconds.
- **Games and apps:** each launch, and the time between a game taking the screen and
  giving it back.
- **Days:** how much you used it each day, for the busiest day and the days count.

It rides on things TV mode already does (the player's position, the music player's
state, games opening and closing). It doesn't poll anything, and nothing on screen
redraws for it. The file is written at most every 30 seconds.

## The files

`~/.local/share/caelestia-tv-mode/stats.json` for your profile, `stats-<profile>.json`
for the others. Plain JSON, small, yours to read.

To start over: Settings → Profile → **Clear <name>'s stats** (press it twice).

---
[← Docs](README.md)
