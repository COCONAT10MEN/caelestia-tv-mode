# Source plugins

A source plugin brings an online library into Watch: a site you use, or a server of your
own. Each plugin gets its own tab in Watch, after *All*, *TV shows*, *Movies* and
*Continue watching*, with everything it has. From there you can:

- open any show or movie and see its details, seasons and episodes,
- play any episode or movie straight from the plugin,
- search everything it has (if the plugin can search),
- add a show or movie to your library, where it sits with your own files,
- download a whole show, one season, the episodes you pick, or a movie,
- pick the plugin's own choices: its settings, and per-title options like a language.

Nothing from a plugin shows up in your library until you add it. Before that, you only
see it in the plugin's own tab.

## Using one

**Add a plugin:** Settings → **Plugins** → **Add a plugin**, then choose the
plugin's folder (the one with `source.json` in it). TV mode copies it to
`~/.local/share/caelestia-tv-mode/sources/<id>/` and its tab appears in Watch.

**Add one from a link:** **Add a plugin from a link**, then type or paste its git link
(`https://github.com/someone/my-plugin`). A plugin added that way gets an **Update** row
under it: press it to get the newest version from the same link. Its own files (a login
it saved) stay.

Only add plugins you trust. A plugin is a program that runs on your computer, as you.

**Remove a plugin:** Settings → **Plugins**, pick it and press **A** twice. Its
folder goes to the trash. Anything you added from it stays in your library, and
downloaded files stay where they are.

**In its tab:** **A** opens a show or movie, **Y** adds it to your library. The list loads
more as you scroll. **Search** (top right, or **/** on a keyboard) searches the plugin's
whole library online, not just what's loaded. A plugin that can't search says so.
**Filter** (top right, where your own tabs have New, or **X**) narrows the tab without
searching: movies or TV shows, plus whatever the plugin offers (a language, a genre ...),
and a **Sort** (A to Z, newest or oldest first) for plugins without one of their own. **Left/right** or **A**
changes one, the tab loads again, and the button shows what's set ("Newest first ·
English"). Your picks stay for next time.

A plugin can also give its tab **rows** of its own ("Trending", "New episodes" ...),
laid out like Home: **up/down** moves between rows, **left/right** along one. Its whole
list is the last row, *Everything*. Set a filter and the tab goes back to the plain list.

**Downloading:** on a show, **Download** opens one screen with everything on it: the
resolution (your last pick marked), what to get (the whole show, from the episode you're
up to, or a season), and every episode with its size. Tick what you want; **Y** ticks
everything in view, **Ctrl+A** everything. The bottom says how many episodes, how big the
batch is and how much room your disk has. On a movie it's just the resolution and its size.

**Its settings:** a plugin can have settings of its own (an order, a quality, a server).
They're under it in Settings → Plugins; **left/right** changes one, and its tab
loads again with the new choice.

**On a show:**
- **Play** works straight away; nothing needs to be added or downloaded first.
- **Add to library** puts the show with your others, and gets it the same details a
  folder you add does: it's matched on TMDB (or AniList, Jikan and TVmaze without a key
  or when TMDB misses), for the real episode names, descriptions, season banners and
  episode pictures. A downloaded episode's picture is a frame from the episode itself.
  Shows added before are matched in the background too. Rather keep the site's own
  details? **Edit** → details from the source, and it stays that way.
- **Download** opens into its menu right out of the button (in the button's own look): the whole show, a season (when there are several), or the episodes you tick.
- On an episode, **Y** downloads it, and **≡** downloads its whole season.
- Each episode says **STREAM**, **DOWNLOADED**, or how far its download has got.
- **Stop downloads** stops whatever is waiting or going for that show.

**On a movie:** Play, Add to library and Download.

**Options for a title:** a plugin can offer choices for one show or movie, like
*Language: Subbed / Dubbed* or *Subtitles: EN*. They're buttons beside Play; pressing one
moves to the next choice, and the episodes are asked for again with it. Each title keeps
its own choice, and it's used for playing and downloading too.

**Skip intro / Skip credits** work on a plugin's episodes like on your own files: TV mode
[finds the times itself](controls.md#skip-intro-and-skip-credits), the plugin sends nothing.

**Downloads** go to your TV shows folder (`<Show (Year)>/Season N/`) or Movies folder
(`<Movie (Year)>/`). TV mode asks for both the first time it starts (Settings → Watch
changes them). Once an episode is downloaded,
it plays from the file, even offline. Downloading adds the show to your library first,
since that's where the files belong.

**Remove from library** (in Edit) takes it out of your library. It's
still in the plugin's tab, and downloaded files stay on disk.

**Where the details come from.** When you add a show or movie, TV mode looks it up on
TMDB, AniList and TVmaze, like a folder you add, even if you never download it. If it
finds a match you get those titles, pictures and episode names; if not, it keeps the
plugin's own. In **Edit → Match** you can switch between the two, or pick another match,
whenever you like. A site often lists each season as a show of its own ("My Show
[Season 2's name]"): TV mode recognises those and uses that season's details. For movies, the online lookup needs a [TMDB key](tmdb-key.md).

Shows in your library are brought up to date when you open them: new episodes join, and
episodes you downloaded stay, even if the plugin stops listing them.

**When things go wrong**, TV mode says what happened instead of showing nothing:

- **Offline**, or the plugin can't be reached: its tab shows the last list it got, marked
  *Offline · as it was 12 Dec, 07:51*. With no saved list yet, you get the reason and
  **Try again**.
- **A video won't play:** the player shows the plugin's reason, with **Try again (X)**.
- **A download fails:** the episode says **FAILED**, and the show page says why.
- **A broken plugin** (a bad `source.json`): it's listed in Settings → Plugins as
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
  "icon": "icon.png",
  "version": "1.0",
  "description": "Everything on my home server.",
  "kinds": ["movie", "show"],
  "search": true,
  "settings": [
    {
      "id": "quality",
      "label": "Quality",
      "sub": "For playing and downloading",
      "choices": [ { "id": "1080", "label": "1080p" }, { "id": "720", "label": "720p" } ],
      "default": "1080"
    }
  ],
  "protocol": 1,
  "command": ["python3", "source.py"]
}
```

| Field | | |
| --- | --- | --- |
| `id` | required | Lowercase letters, numbers, `-` and `_`, starting with a letter or number, up to 41 characters. It names its folder and its ids, so don't change it later. |
| `command` | required | What to run on the PC, as a list. It runs inside the plugin's folder. |
| `main` | | The Python file with an `answer` function, for the phone. The PC doesn't read it yet. See [Working on the phone too](#working-on-the-phone-too-version-4). |
| `kinds` | required | What it has: `["movie"]`, `["show"]` or `["movie", "show"]`. TV mode only asks for these. |
| `name` | | Shown on the tab and in Settings. The id if you leave it out. |
| `icon` | | The plugin's own picture: a `.png`, `.svg`, `.jpg` or `.webp` file in its folder (square, 64 px or bigger; `icon.png`, or a path like `art/logo.svg`). Or a [Material Symbols](https://fonts.google.com/icons) name, like `movie` or `dns`. Shown on its tab and in Settings. |
| `version`, `description` | | Shown in Settings (up to 20 and 200 characters). |
| `search` | | `true` if it answers `search` (below). Without it, Search on its tab says it can't. |
| `rows` | | `true` if it answers `rows` (below): its tab then shows them like Home. |
| `settings` | | Choices that apply to the whole plugin, shown under it in Settings (up to 8). See [Settings and options](#settings-and-options). |
| `filters` | | Choices that narrow the plugin's tab (a language, a genre ...), in the tab's Filter menu (up to 8). See [Filters](#filters). |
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
| `stream movie <id>` | Where to play a movie from: `{"url": ..., "headers": {...}, "subtitles": [...], "qualities": [...]}` |
| `stream episode <id>` | The same for an episode (by the episode's id) |
| `search <words> [<page>]` | What matches, movies and shows together: `{"items": [...], "next": <page> \| null}`. Each item says its `"kind"`: `"movie"` or `"show"`. Only asked if `"search": true`. |
| `rows` | The rows for its tab: `{"rows": [{"title": "Trending", "items": [...]}, ...]}`, items like in `search` (each with its `"kind"`). Up to 12 rows of 40. Only asked if `"rows": true`, and only while no filter is set. |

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

`movie <id>` and `show <id>` can also send a `trailer` and an `intro` (the opening): a
link to a video, a page yt-dlp knows (YouTube), or an absolute path on this computer.
Each gets its own button beside Play. Neither is required, and one you add yourself in
Edit → Videos is used instead:

```json
"trailer": "https://example.com/trailer.mp4",
"intro": "https://example.com/opening.mp4"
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
      "backdrop": "https://example.com/s1-wide.jpg",
      "episodes": [
        { "id": "7-1-1", "number": 1, "title": "Pilot", "description": "...", "thumb": "https://example.com/e1.jpg", "runtime": 1320 }
      ]
    }
  ]
}
```

Episode ids must be unique among all your episodes, and must never change: TV mode
remembers where you stopped watching by them.

`movie <id>` and `show <id>` may also send `"options"`, choices for that one title. See
[Settings and options](#settings-and-options).

### What shows where

Everything TV mode shows for a show or movie from a plugin comes from these fields. Send
what you have; anything left out is simply not shown, and nothing breaks.

| Field | Where it shows |
| --- | --- |
| `title` | Tiles, the details, the show or movie page, Continue watching, the player |
| `year` | Under the title (left out, or `0`: not shown) |
| `description` | The details at the top of the tab, the show or movie page |
| `genres` | After the year, up to three |
| `runtime` (movies) | After the year, like *1h 32m* |
| `cover` | Portrait tiles, the movie page's poster. With no `backdrop`, also a soft, blurred background, and the wide tile shows the whole poster |
| `backdrop` | The background behind the details, landscape tiles, and the focused tile in *mixed* covers. Send one if you can: it's what makes a plugin look like the rest of Watch |
| season `name` | The season tabs or rows (else *Season N*) |
| season `poster` | Beside its episodes, when Settings → Watch → Season posters is on |
| season `backdrop` | The background while you're on one of that season's episodes (else the show's) |
| `trailer`, `intro` | Buttons beside Play on the title's page |
| episode `title`, `description` | The episode cards (titles only when Episode names is on) |
| episode `thumb` | The episode card's picture (16:9); without one the card shows the episode number over the show's picture, blurred |
| episode `runtime` | How long, on the episode card and in the player |
| `options` | Buttons beside Play on the title's page |

A stream:

```json
{
  "url": "https://example.com/video/7-1-1.m3u8",
  "headers": { "Authorization": "Bearer ..." },
  "subtitles": [ { "url": "https://example.com/7-1-1.en.vtt", "lang": "en" } ]
}
```


Where the intro and the credits are isn't the plugin's job: TV mode finds that itself, for
every source (an `intro` or `outro` in the answer is ignored).

A stream may also offer other resolutions, each with its own link. The player then shows
a **Resolution** button beside Speed (and a row in its Settings; Auto plays `url`), remembers the pick for your plugin,
and reloads the video where it was when you change it:

```json
"qualities": [
  { "label": "1080p", "url": "https://example.com/video/7-1-1/1080.m3u8" },
  { "label": "720p", "url": "https://example.com/video/7-1-1/720.m3u8" }
]
```

Downloads use them too: TV mode asks which one before it downloads, and the job fetches
that `url`. Ask the site for each resolution yourself and only list the ones it really has. Labels
are up to 20 characters, up to 12 of them; `headers` apply to all.

`url` can be a video file, an HLS (`.m3u8`) or DASH playlist, an absolute path or a
`file://` link. `headers` are sent with the video, for links that need a login or a
token. Both are optional. Hand out links that work for a while: TV mode asks again
whenever it plays, and for each download.

### Settings and options

Some things only your plugin knows about: a show that comes subbed or dubbed, a server to
use, a quality. Two kinds of choices cover them, both in the same shape:

```json
{
  "id": "language",
  "label": "Language",
  "sub": "Shown under the label (optional)",
  "choices": [ { "id": "sub", "label": "Subbed" }, { "id": "dub", "label": "Dubbed" } ],
  "default": "sub"
}
```

- **Settings** go in `source.json` (`"settings": [...]`) and apply to everything. They
  show under the plugin in Settings → Plugins.
- **Options** come with a title, in what `movie <id>` or `show <id>` prints
  (`"options": [...]`), and can be different for every title. They show as buttons on its
  page, like *Language: Subbed*.

Each needs at least two choices (up to 30), and up to 8 of each are shown. An id is
letters, numbers, `-` and `_`.

Whatever is picked comes back to you in every call, in the `TV_OPTIONS` environment
variable, as JSON: your settings, then the title's options on top (every one has a value,
its `default` until someone picks another; the phone leaves some out, see
[below](#working-on-the-phone-too-version-4)):

```python
import json, os
options = json.loads(os.environ.get("TV_OPTIONS") or "{}")
if options.get("language") == "dub":
    ...
```

The title's options come with every call about that title: `show <id>` and `movie <id>`
(so the episodes can follow the choice), and `stream` and downloads of it or its
episodes. Lists and search get the settings and the tab's [filters](#filters). When a title's option changes, TV mode
asks for the title again; when a setting changes, it loads the plugin's tab again.
Answers are saved per choice, so offline you still get the last copy for that choice.

The example plugin uses both: an *Order* setting for its lists, and a *Subtitles* option
on Sintel that picks which subtitles `stream` sends.

### Filters

On a plugin's tab, the button on the right is **Filter** (there's no New there: that's for
your own folders). Its menu always has **Show: Movies and TV shows / Movies / TV shows**
when the plugin has both, and TV mode handles that one itself: it only asks for the kind
picked. Your own filters come after it. They have the same shape as settings:

```json
"filters": [
  {
    "id": "language",
    "label": "Language",
    "choices": [ { "id": "any", "label": "Any" }, { "id": "en", "label": "English" }, { "id": "ja", "label": "Japanese" } ],
    "default": "any"
  }
]
```

What's picked comes in `TV_OPTIONS` with `movies`, `shows` and `search` (beside your
settings, so give them different ids), and the tab loads again whenever a filter
changes. Narrow the list on your side, or better, ask the site for exactly that. Make the
default the choice that filters nothing. Picks are remembered per plugin. A sort order is
just another filter (give it the id `sort` or `order` and it gets a sort icon). Without
one, TV mode adds its own Sort, which only orders the pages loaded so far: a sort of
your own that asks the site is better. The example plugin has *Order* and *Released*.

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
- a plugin that takes too long: 40 seconds for lists, pages and search, 60 for streams.

### What TV mode gives you

- The program runs in the plugin's folder, with nothing on stdin.
- `TV_SOURCE_DIR` is the plugin's folder, and `TV_SOURCE_CACHE` a folder of its own for
  logins, tokens or a cache. It's kept until the plugin is removed.
- `TV_PROTOCOL` is `1`.
- `TV_OPTIONS` is what's picked in its settings and the title's options, as JSON (see
  above).

TV mode keeps a copy of every list and page you send (not search results or streams). That's what it shows while you're
offline, so you don't need offline handling of your own.

### Trying it out

Run the commands yourself:

```bash
python3 source.py shows
```

```bash
python3 source.py stream episode 7-1-1
```

```bash
TV_OPTIONS='{"language": "dub"}' python3 source.py show 7
```

Then add it in Settings → Plugins. To see exactly what TV mode makes of it, with
its checks and error messages, use the helper TV mode itself uses:

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/helpers/sources.py call my-server shows
```

To update a plugin you've added, add its folder again: the new files replace the old
ones, and anything your program saved in its folder stays. To share it, put it on GitHub
(next section).

### Working on the phone too (version 4)

> **Version 4 isn't released yet.** The Android app only exists as a development version, and
> details may still change. Your plugin keeps working on the PC as it is.

| | Today |
| --- | --- |
| Plugins running on the phone by themselves, without the PC | Works in the development version |
| Adding one on the phone from a link, a `.tvplugin` or a zip | Works in the development version |
| Opening a `.tvplugin` on the PC | **Planned.** Use the folder or the git link. |
| Plugins and their settings syncing between PC and phone | **Planned.** Add the plugin on each device. |
| `main` and `answer` used by the PC | **Planned.** The PC runs `command`, so keep it. |
| A tool that checks and packs a plugin | **Planned.** Zip it yourself (below). |

The phone asks the site directly. Android can't start programs the way a PC can, so the app
loads your Python file and calls one function in it, `answer`.

#### A complete example

Two files in one folder. It works on the PC (version 3 too) and on the phone. Copy it, then
change where the data comes from.

`source.json`:

```json
{
  "id": "my-server",
  "name": "My Server",
  "version": "1.0",
  "description": "Everything on my home server.",
  "kinds": ["movie", "show"],
  "search": true,
  "protocol": 1,
  "main": "source.py",
  "command": ["python3", "source.py"]
}
```

`source.py`:

```python
TRAILER = "https://download.blender.org/durian/trailer/sintel_trailer-1080p.mp4"
MOVIES = [{"id": "sintel", "title": "Sintel (trailer)", "year": 2010, "runtime": 52}]
SHOWS = [{"id": "trailers", "title": "Blender Trailers", "year": 2010}]
EPISODES = [{"id": "trailers-1-1", "number": 1, "title": "Sintel"}]
VIDEOS = {
    ("movie", "sintel"): TRAILER,
    ("episode", "trailers-1-1"): TRAILER,
}


def error(code, message):
    return {"error": {"code": code, "message": message}}


def answer(args, tv):
    # args: the command, like ["shows"], ["show", "7"] or ["stream", "episode", "7-1-1"]
    command, rest = args[0], args[1:]
    if command == "movies":
        return {"items": MOVIES, "next": None}
    if command == "shows":
        return {"items": SHOWS, "next": None}
    if command == "movie":
        found = next((m for m in MOVIES if m["id"] == rest[0]), None)
        return found or error("not_found", "No such movie.")
    if command == "show":
        found = next((s for s in SHOWS if s["id"] == rest[0]), None)
        if not found:
            return error("not_found", "No such show.")
        return {**found, "seasons": [{"number": 1, "episodes": EPISODES}]}
    if command == "stream":
        url = VIDEOS.get((rest[0], rest[1]))
        return {"url": url} if url else error("not_found", "No such video.")
    if command == "search":
        every = [dict(m, kind="movie") for m in MOVIES] + [dict(s, kind="show") for s in SHOWS]
        return {"items": [i for i in every if rest[0].lower() in i["title"].lower()], "next": None}
    return error("failed", "Unknown command.")


if __name__ == "__main__":      # the PC runs the file as a program
    import json, os, sys
    from types import SimpleNamespace
    here = os.path.dirname(os.path.abspath(__file__))
    print(json.dumps(answer(sys.argv[1:], SimpleNamespace(
        options=json.loads(os.environ.get("TV_OPTIONS") or "{}"),
        cache=os.environ.get("TV_SOURCE_CACHE") or os.path.join(here, ".cache"),
        dir=here, device="pc"))))
```

Try it with `python3 source.py shows`. The commands and the answers are the ones above; only
the way in and out changes. `answer` returns a dict of plain JSON values (text, numbers,
lists, `None`): no sets, bytes or dates.

`tv` has these four things and nothing else (no helper for web requests: use `urllib.request`):

| | |
| --- | --- |
| `tv.options` | What's picked in its settings, filters and the title's options (was `TV_OPTIONS`) |
| `tv.cache` | Its own folder for logins and saved data (was `TV_SOURCE_CACHE`) |
| `tv.dir` | The plugin's folder, read only (was `TV_SOURCE_DIR`) |
| `tv.device` | `"pc"` or `"android"`. You should rarely need it. |

Read options with a default, `tv.options.get("language", "sub")`, never
`tv.options["language"]`. The phone sends filters only with `movies` and `shows` (not with
`search` yet), and a title's option only once someone has picked it.

#### Check the rest of your code

| Change this | To this |
| --- | --- |
| Starting other programs (`subprocess`, `curl`, `ffmpeg`, `yt-dlp`, a browser) | Do it in Python. The phone has none of them. |
| Packages from pip | Python's own library only: the phone has Python 3.14 and no pip packages (no `requests`). A package that's only `.py` files can be copied into your folder, with its license. Compiled ones can't be used. |
| `import` of another file in your folder | Put `sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))` above it (and `import os, sys`): the phone doesn't look in your folder by itself. Give the file a name no other plugin has, like `my_server_api.py`. |
| Opening a file by its name alone (`open("list.json")`) | `os.path.join(tv.dir, "list.json")`. On the phone the plugin doesn't run inside its folder. |
| Reading `sys.argv` or `os.environ` | `args` and `tv` |
| `print` and `sys.exit` | `return` the answer |
| Work done when the file loads (a request, reading a login) | Do it inside `answer`. The file is loaded once and then called many times. |
| Options or the current title kept in global variables | Pass them along. Several calls can run at the same time. |
| Requests without a time limit | `urllib.request.urlopen(request, timeout=15)` |
| Saving next to `source.py`, or in the home folder | Save in `tv.cache`, by writing a new file and then `os.replace`. An update on the phone replaces the plugin's whole folder. |
| Pictures, videos or subtitles as a path on this computer | An `http(s)` link. The phone ignores anything else. |
| A Material Symbols name as `icon` | A picture in your folder. The phone shows a standard icon for names. |
| Stream links kept for later | Ask the site again for each `stream`. Many sites tie a link to the device that asked. |

Good to know about the phone:

- Send streams both devices can play: MP4, MKV or WebM files, HLS or DASH. `headers` work on both.
- Name `qualities` by their height, like `1080p`: the phone reads the number.
- It waits 45 seconds for lists, pages and search, and 60 for streams. It only uses the
  internet over Wi-Fi.
- Search shows only your first page, so put the best matches first.
- It doesn't use your `trailer` and `intro`; it looks for a trailer itself.
- For `auth`, `unavailable` and `failed` it says "*Name* has a problem." and your `message`
  (up to 200 characters), so say in the message what to do.

**A plugin without `main`** can still run on the phone if its `command` is just Python and one
file, like `["python3", "source.py"]`, and it follows the table above (`sys.argv`,
`os.environ`, `print` and `sys.exit` are fine then). Add `main` anyway: it's the standard from
version 4 on. A plugin in another language, or with a longer `command`, can't be added on the
phone: "It only works on a PC".

**Adding it on the phone:** in the app, **Plugins** → **Add from a link** (a public GitHub,
GitLab or Codeberg page) or **Add from a file** (a `.tvplugin` or a zip). It shows the name,
icon, version and description, and asks first. One added from a link gets **Look for an
update**. For one from a file, add the newer file: it replaces the old one. Settings and
`tv.cache` stay.

### One file to share: `.tvplugin` (version 4)

> **Works on the phone in the development version. Opening it on the PC is planned**: until
> then, PC users add your git link, or unzip the file and add the folder.

Your whole plugin in one file: a zip with `source.json` at the top (not inside a folder),
renamed.

```
my-server.tvplugin
  source.json
  source.py
  icon.png
  LICENSE
```

Make one from inside your plugin's folder, naming the files and folders that belong in it:

```bash
python3 -m zipfile -c ../my-server.tvplugin source.json source.py icon.png LICENSE
```

- Leave out `.git`, `__pycache__`, `.cache` and above all **your own login or keys**.
- No links (symlinks), nothing outside the folder, at most 500 files and 20 MB unpacked.
- Raise `version` with every change: people see the old and the new one before they update.
- A plugin added from a file can't look for updates by itself. For that, share the git link.

You can attach the file to your GitHub release; adding by git link keeps working.

**Planned:** double-clicking it on the PC to add it, and a plugin added on one device being
added on the other too, with its settings (logins won't be copied).

### Putting it on GitHub

A plugin on GitHub can be added by pasting its link in Settings → Plugins → **Add a
plugin from a link**, and gets an **Update** row there. For that the repository has to
look like this:

```
my-plugin/                 the repository's root
  source.json              required, at the root (not in a subfolder)
  source.py                the program source.json runs (and its `main`, for the phone)
  icon.svg                 or icon.png, square, 64 px or bigger (optional)
  README.md
  LICENSE
  .gitignore
  screenshots/             optional, for the README
    tab.png
```

What TV mode does with the link, and what that means for the repository:

- **It copies the default branch** (`main`), as it is right now: no releases, tags or
  zips needed. Whatever is on `main` is what people get, so keep work in progress on
  another branch.
- **It copies the whole repository** into the plugin's folder (all but `.git`). Keep it
  small (the phone takes at most 500 files and 20 MB): screenshots are fine, videos and test data are better left out or linked.
- **One plugin per repository**, with `source.json` at the root. A repository holding
  several plugins in subfolders can't be added by link.
- **Make the repository public.** TV mode doesn't sign in to GitHub, so a private one
  only works for someone whose git is already signed in.
- **Never change `id`.** Update refuses a link whose `id` changed ("The link now has a
  different plugin").
- **Raise `version` with every change you push.** Update compares it: "updated: 1.2 → 1.3" when it
  went up, "is up to date" when it didn't, even if the files changed.
- **No secrets in the repository.** A login or API key the user types goes in
  `TV_SOURCE_CACHE` (`~/.cache/caelestia-tv-mode/sources/<id>/own/`, kept through updates); say in the README where to put it. On the
  PC, files your program writes into its own folder stay too, but not on the phone.
- **Dependencies:** TV mode installs nothing for you. The Python standard library always
  works; anything else (a pip package, `yt-dlp` ...) goes in the README's Requirements,
  and the plugin should fail with a clear `failed` error that names what's missing.

**.gitignore:**

```
__pycache__/
*.pyc
```

**LICENSE:** any license you like. MIT is the simplest if you want people to share and
change it.

**README.md:** copy this and fill it in:

````markdown
# My Plugin

A source plugin for [Caelestia TV Mode](https://github.com/COCONAT10MEN/caelestia-tv-mode)
that brings My Service into Watch.

✅ Tested with TV mode 3.5.0

![My Plugin's tab in Watch](screenshots/tab.png)

## Install

1. Open TV mode → Settings → **Plugins** → **Add a plugin from a link**.
2. Paste `https://github.com/you/my-plugin` and confirm.
3. Its tab appears in Watch.

Or from a terminal:

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/helpers/sources.py install https://github.com/you/my-plugin
```

## Update

Settings → **Plugins** → My Plugin → **Update**.

## Remove

Settings → **Plugins**, pick My Plugin and press **A** twice. Shows and movies you
added from it stay in your library, and downloads stay on disk.

## Requirements

- TV mode 3.5.0 or newer
- Python 3 (nothing else)

## What it can do

- Movies and TV shows, search, rows on its tab
- Filters: Order, Genre
- Settings: Quality (1080p / 720p)
- Per-show option: Language (Subbed / Dubbed)
- Downloads in 1080p and 720p

## Logging in (only if it needs one)

Put your token in `~/.cache/caelestia-tv-mode/sources/my-plugin/own/token.txt`, then
open the tab again.

## License

MIT. See [LICENSE](LICENSE).
````

Before you share the link, check it works from a clean start: remove the plugin in
Settings, add it again from the link, open its tab, play something and press Update.
The same from a terminal:

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/helpers/sources.py install https://github.com/you/my-plugin
```

```bash
python3 ~/.config/caelestia/plugins/caelestia-tv-mode/helpers/sources.py update my-plugin
```

### Making one with an AI assistant

Give it this page, the example folder and your service's API docs, and ask something
like:

> Write a TV mode source plugin for my service, following docs/source-plugins.md and
> starting from examples/source-plugin. My API is at https://..., it lists movies at
> /api/movies?page=N and shows at /api/shows, a show's episodes are at /api/shows/ID,
> and a video's stream link is at /api/play/ID. Search is /api/search?q=WORDS. Shows come
> subbed or dubbed (?lang=sub|dub): make that a per-show option. Log in with the token in
> token.txt. Use the error codes from the docs for failed logins and missing items, and
> include a backdrop and episode thumbnails where the API has them.

Then try each command from a terminal as shown above before adding it.

## License

Your plugin is yours: license it however you like. TV mode is MIT licensed, so you're free
to copy the example. If you build on TV mode itself, please credit COCONAT10MEN.

---
[← Back to the docs](README.md)
