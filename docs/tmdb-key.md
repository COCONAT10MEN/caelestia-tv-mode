# Getting a TMDB key

TMDB is the only thing TV mode uses that needs a key, and it's optional. Without it you
still get your shows, matched on AniList and TVmaze, and your movies, named from the
files. With it, movies get proper posters and backdrops too, and shows get TMDB's artwork
and episode details, which are usually the most complete.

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

TMDB comes first when you have a key. These fill in whatever it's missing, and do the
whole job when there's no key. None of them need an account:

- [AniList](https://anilist.co) and [Jikan](https://jikan.moe) (MyAnimeList) for anime,
  including seasons that TMDB lumps together, like a second season listed as part of the
  first
- [TVmaze](https://www.tvmaze.com) for regular shows: covers, backdrops, season posters,
  episode names, descriptions and pictures
- Deezer, iTunes, LRCLIB and Wikipedia for music covers, lyrics and artist info

Without a key, TMDB just isn't asked. Shows are matched on AniList and TVmaze, and movies
on AniList (anime films). Other movies keep the name from the file and a picture from the
video, and you can set a cover yourself in Edit.

This product uses the TMDB API but is not endorsed or certified by TMDB.

---
[← Docs](README.md)
