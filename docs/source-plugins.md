# Source plugins

A source plugin brings an online library into Watch: a site you use, or a server of your
own. Each plugin gets its own tab in Watch, after *All*, *TV shows*, *Movies* and
*Continue watching*, with everything it has. From there you can:

- open any show or movie and see its details, seasons and episodes,
- play any episode or movie straight from the plugin,
- add a show or movie to your library, where it sits with your own files,
- download a whole show, one season, the episodes you pick, or a movie.

Nothing from a plugin shows up in your library until you add it. Before that, you only
see it in the plugin's own tab.

## Using one

**Add a plugin:** Settings → **Source plugins** → **Add a plugin**, then choose the
plugin's folder (the one with `source.json` in it). TV mode copies it to
`~/.local/share/caelestia-tv-mode/sources/<id>/` and its tab appears in Watch.

Only add plugins you trust. A plugin is a program that runs on your computer, as you.

**Remove a plugin:** Settings → **Source plugins**, pick it and press **A** twice. Its
folder goes to the trash. Anything you added from it stays in your library, and
downloaded files stay where they are.

**In its tab:** **A** opens a show or movie, **Y** adds it to your library. The list loads
more as you scroll.

**On a show:**
- **Play** works straight away; nothing needs to be added or downloaded first.
- **Add to library** puts the show with your others.
- **Download** asks what you want: the whole show, a season, or the episodes you tick.
- On an episode, **Y** downloads it, and **≡** downloads its whole season.
- Each episode says **STREAM**, **DOWNLOADED**, or how far its download has got.
- **Stop downloads** stops whatever is waiting or going for that show.

**On a movie:** Play, Add to library and Download.

**Downloads** go to `~/Videos/TV mode/<Plugin>/<Show (Year)>/Season N/` unless you pick
another folder in Settings → Watch → **Downloads go to**. Once an episode is downloaded,
it plays from the file, even offline. Downloading adds the show to your library first,
since that's where the files belong.

**Remove from library** (on the show, or in Edit) takes it out of your library. It's
still in the plugin's tab, and downloaded files stay on disk.

**Where the details come from.** Shows and movies you add keep the plugin's own title,
pictures and episode names. In **Edit** you can switch to **Details: online**, which looks
it up on TMDB, AniList and TVmaze, like a folder you add. Switch back the same way. For
movies, the online lookup needs a [TMDB key](tmdb-key.md).

Shows in your library are brought up to date when you open them: new episodes join, and
episodes you downloaded stay, even if the plugin stops listing them.

**When things go wrong**, TV mode says what happened instead of showing nothing:

- **Offline**, or the plugin can't be reached: its tab shows the last list it got, marked
  *Offline · as it was 12 Dec, 07:51*. With no saved list yet, you get the reason and
  **Try again**.
- **A video won't play:** the player shows the plugin's reason, with **Try again (X)**.
- **A download fails:** the episode says **FAILED**, and the show page says why.
- **A broken plugin** (a bad `source.json`): it's listed in Settings → Source plugins as
  *Not a plugin*, with the reason.

## Making one

A plugin is a folder with a `source.json` and a program. TV mode runs that program with a
command, reads one JSON object from what it prints, and that's it. Use any language you
like. There's a full working example in
[`examples/source-plugin`](../examples/source-plugin): Blender's open movies, read from a
JSON file. The easiest way to start is to copy it and change where the data comes from.

```
my-plugin/
  source.json
  source.py        (or whatever source.json says to run)
```

### source.json

```json
{
  "id": "my-server",
  "name": "My Server",
  "icon": "dns",
  "version": "1.0",
  "description": "Everything on my home server.",
  "kinds": ["movie", "show"],
  "protocol": 1,
  "command": ["python3", "source.py"]
}
```

| Field | | |
| --- | --- | --- |
| `id` | required | Lowercase letters, numbers, `-` and `_`. It names its folder and its ids, so don't change it later. |
| `command` | required | What to run, as a list. It runs inside the plugin's folder. |
| `kinds` | required | What it has: `["movie"]`, `["show"]` or `["movie", "show"]`. TV mode only asks for these. |
| `name` | | Shown on the tab and in Settings. The id if you leave it out. |
| `icon` | | A [Material Symbols](https://fonts.google.com/icons) name, like `movie`, `live_tv` or `dns`. |
| `version`, `description` | | Shown in Settings. |
| `protocol` | | `1`, the version described here. |

### The commands

Movies and shows each have their own commands and their own ids, so a movie and a show
can both have the id `1` without getting mixed up. The same goes for a movie and an
episode.

| TV mode runs | You print |
| --- | --- |
| `movies [<page>]` | A page of movies: `{"items": [movie, ...], "next": <page> \| null}` |
| `shows [<page>]` | A page of shows, the same way |
| `movie <id>` | One movie |
| `show <id>` | One show, with its seasons and episodes |
| `stream movie <id>` | Where to play a movie from: `{"url": ..., "headers": {...}, "subtitles": [...]}` |
| `stream episode <id>` | The same for an episode (by the episode's id) |

`<page>` is whatever you sent as `next` last time; the first page is asked for without
one. Send `"next": null` on the last page. Twenty or so items per page works well.

A movie or show in a list:

```json
{
  "id": "42",
  "title": "Big Buck Bunny",
  "year": 2008,
  "description": "A giant rabbit gets his revenge.",
  "cover": "https://example.com/poster.jpg",
  "backdrop": "https://example.com/wide.jpg",
  "genres": ["Animation", "Comedy"],
  "runtime": 596
}
```

Only `id` and `title` are required. `cover` is a portrait poster (2:3), `backdrop` a wide
picture (16:9). Pictures can be `http(s)` links or absolute paths on this computer.
`runtime` is in seconds. Lists don't need seasons; `show <id>` brings them:

```json
{
  "id": "7",
  "title": "My Show",
  "year": 2021,
  "cover": "https://example.com/show.jpg",
  "seasons": [
    {
      "number": 1,
      "name": "Season 1",
      "poster": "https://example.com/s1.jpg",
      "episodes": [
        { "id": "7-1-1", "number": 1, "title": "Pilot", "description": "...", "thumb": "https://example.com/e1.jpg", "runtime": 1320 }
      ]
    }
  ]
}
```

Episode ids must be unique among all your episodes, and must never change: TV mode
remembers where you stopped watching by them.

A stream:

```json
{
  "url": "https://example.com/video/7-1-1.m3u8",
  "headers": { "Authorization": "Bearer ..." },
  "subtitles": [ { "url": "https://example.com/7-1-1.en.vtt", "lang": "en" } ]
}
```

`url` can be a video file, an HLS (`.m3u8`) or DASH playlist, an absolute path or a
`file://` link. `headers` are sent with the video, for links that need a login or a
token. Both are optional. Hand out links that work for a while: TV mode asks again
whenever it plays, and for each download.

### Errors

When something goes wrong, print this instead (and exit with 0):

```json
{ "error": { "code": "auth", "message": "Your session ran out. Sign in on the website again." } }
```

| `code` | TV mode says |
| --- | --- |
| `offline` | You're offline |
| `timeout` | *Name* took too long to answer. |
| `auth` | *Name* needs you to sign in again. |
| `not_found` | *Name* doesn't have this any more. |
| `unavailable` | *Name* isn't working right now. Try again later. |
| `failed` | *Name* couldn't do that. |

Your `message` is shown under it, so keep it short and say what to do. You don't have to
catch everything. TV mode also handles these on its own:

- a program that crashes or prints something that isn't JSON,
- an answer that doesn't follow the shapes above (it shows "sent back something TV mode
  can't read"),
- no internet (it checks before blaming the plugin),
- a plugin that takes too long: 40 seconds for lists and pages, 60 for streams.

### What TV mode gives you

- The program runs in the plugin's folder, with nothing on stdin.
- `TV_SOURCE_DIR` is the plugin's folder, and `TV_SOURCE_CACHE` a folder of its own for
  logins, tokens or a cache. It's kept until the plugin is removed.
- `TV_PROTOCOL` is `1`.

TV mode keeps a copy of every list and page you send. That's what it shows while you're
offline, so you don't need offline handling of your own.

### Trying it out

Run the commands yourself:

```bash
python3 source.py shows
```

```bash
python3 source.py stream episode 7-1-1
```

Then add it in Settings → Source plugins. To see exactly what TV mode makes of it, with
its checks and error messages, use the helper TV mode itself uses:

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/helpers/sources.py call my-server shows
```

To update a plugin you've added, add its folder again: the new files replace the old
ones, and anything your program saved in its folder stays. The helper can also install
straight from a git repository:

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/helpers/sources.py install https://github.com/you/my-plugin.git
```

### Making one with an AI assistant

Give it this page, the example folder and your service's API docs, and ask something
like:

> Write a TV mode source plugin for my service, following docs/source-plugins.md and
> starting from examples/source-plugin. My API is at https://..., it lists movies at
> /api/movies?page=N and shows at /api/shows, a show's episodes are at /api/shows/ID,
> and a video's stream link is at /api/play/ID. Log in with the token in token.txt.
> Use the error codes from the docs for failed logins and missing items.

Then try each command from a terminal as shown above before adding it.

## License

Your plugin is yours: license it however you like. TV mode is MIT licensed, so you're free
to copy the example. If you build on TV mode itself, please credit COCONAT10MEN.

---
[← Back to the docs](README.md)
