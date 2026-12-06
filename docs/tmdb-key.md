# Getting a TMDB key

TMDB is the only thing TV mode uses that needs a key, and it's optional. Without it you
still get your shows and movies, named from the files, with thumbnails taken from the
videos themselves. With it you get proper posters, backdrops, episode names and
descriptions, and season posters.

The key is free and it's yours. It stays in `~/.config/caelestia/tv-mode.json` on your
computer and is only ever sent to TMDB.

## Steps

1. Make an account at [themoviedb.org](https://www.themoviedb.org/signup) and confirm
   your email.
2. Open [Settings → API](https://www.themoviedb.org/settings/api) (your picture at the top
   right → Settings → API on the left).
3. Ask for a key. Pick **Developer**, accept the terms, and fill in the short form:
   - Type of use: personal
   - Application name: anything, like `TV mode`
   - Application URL: anything, like `localhost`
   - Summary: one line is enough, like "Covers and episode names for my own videos"
4. Once it's approved (usually right away) the page shows two things: an **API Key** (32
   characters) and an **API Read Access Token** (a long one). Either works. The short
   one is easier to type with a controller.
5. Paste it into TV mode, in either place:
   - on the desktop: *Settings → Display & Sound → TV Mode → Watch → TMDB key*
   - in TV mode: your picture → **Settings** → **Watch** → **TMDB key**

Shows and movies you already added pick up their artwork the next time TV mode opens.

## No key? Still covered

These are used with or without a key, and none of them need an account:

- [AniList](https://anilist.co) and [Jikan](https://jikan.moe) (MyAnimeList) for anime
  seasons that TMDB lumps together, like a second season listed as part of the first
- [TVmaze](https://www.tvmaze.com) for season names and episode names TMDB doesn't have
- Deezer, iTunes, LRCLIB and Wikipedia for music covers, lyrics and artist info

This product uses the TMDB API but is not endorsed or certified by TMDB.

---
[← Docs](README.md)
