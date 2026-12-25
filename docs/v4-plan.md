# V4 plan: TV mode and your phone as one

Work in progress on the `dev` branch. Nothing here is in a release yet.

## What it is

An **optional official plugin**. TV mode ships without it: Settings → Plugins → Official
plugins → add. Without it TV mode is exactly what it is today, with nothing extra running.

With it, every device at home shares one library and one set of profiles, over the home
network only.

| Device | How | Shares its own files | Plays | Controls the TV |
|---|---|---|---|---|
| PC / TV on Linux | TV mode + the plugin | yes | yes | yes |
| Android | our own native app | yes, what you choose | yes | yes |
| Another Linux PC or TV | TV mode + the plugin, signed in to the same profile | yes | yes | yes |
| iPhone, iPad, Windows, any browser | the website | **no** | yes | yes |

## Rules

- **Our UI everywhere.** Jellyfin is only an engine on the PC. Its own pages are never shown
  and its web client is switched off.
- **Home network only.** No mobile data, no relay, no account, no cloud. The phone app only
  talks to the PC on Wi-Fi, and the link refuses addresses from outside the home network.
- **Nothing is copied unless asked.** Devices tell each other *what* they have (titles,
  pictures, progress). The video itself moves only when somebody plays or downloads it.
- **A browser never shares.** It can watch and control, nothing else.
- **Each device decides what it shares**, folder by folder, and can stop at any time.
- **No native Windows app.** Windows uses the website.

## The parts

1. **The link** (in the plugin, on the PC). Pairing, devices, profiles, progress, the remote
   and the website. It answers phones and browsers, and TV mode talks to it locally.
2. **Jellyfin** (on the PC, hidden, reachable only by the link). Converts a video when a
   phone or browser can't play the original. Jellyfin has no Android server, so it can't be
   the phone's side.
3. **The Android app** (Kotlin, Jetpack Compose, Media3). Plays, downloads, controls, and
   serves the files you chose to the other devices.
4. **The website** (served by the link). Built for iPhone first, then other phones and PCs.

TV mode stays the owner of the PC's library: edits, artwork, combined shows and matches are
what every device sees.

## How things work

- **Pairing:** TV mode shows a QR code and a short code. Each device gets its own key, which
  can be removed from TV mode. A profile with a PIN asks for it on every device.
- **Same title on two devices:** matched by TMDB id, season and episode, or by the file
  itself when there is no match. It shows once, with where it's available.
- **Carry on elsewhere:** progress is kept per profile and per title, not per file. If the
  file is only on the phone, the TV plays it from the phone, and the other way round.
- **A device that's away:** its titles stay visible but dimmed, with the reason. Progress made
  away is kept with its time and merged on return: the newest wins.
- **Playing:** the original file when the device can play it, converted by the PC when not.

## Plugins on every device

A plugin added on the PC or in the Android app (SweetFox, WCO, one you made) is there on both.

- **Synced both ways:** adding, updating, removing, and its settings. The newest version wins. A
  device that's away catches up when it's back on the home network.
- **Not synced:** a login a plugin saved. It stays on the device it was typed on.
- **Each device runs them by itself.** The phone never needs the PC for a plugin, and the PC
  never needs the phone. The Android app carries its own Python and calls the plugin's `answer`
  function; TV mode calls the same one. Only Python's own library, no other programs.
- **What plugin makers change** is in [Source plugins](source-plugins.md#working-on-the-phone-too-version-4).
  It stays compatible with version 3. A plugin that hasn't changed works on the PC only, and says so.
- **Wi-Fi only** on the phone, like everything else in the app.
- **SweetFox and WCO** already use nothing but Python's own library, so they mainly need the new
  way in: `answer`, `tv.options` and `tv.cache`.
- **To prove first:** Python inside the app with both of them really playing a video on the phone,
  how much bigger it makes the app, and stopping a plugin that hangs without closing the app.
- **The website** can use what's installed but can't add or remove plugins.

### One file: `.tvplugin`

Like an APK, but it adds to the app instead of installing a new one.

- **What it is:** a zip with `source.json` at its top and the plugin's files, exactly the folder
  the plugin standard already describes. Folders and git links keep working.
- **On the PC:** double-clicking it opens TV mode with the plugin's name, icon, version and
  description, and asks before adding it.
- **On Android:** opening it from Files, a download or a chat goes to the app, which asks the same.
- **Never silent:** a plugin runs code, so a file always asks first, and so does a newly synced
  one the first time it would run on another device. The file is checked before anything is
  unpacked: no paths outside its folder, no links, a size limit, a valid `source.json`.
- **Update link:** the file can name its git link, so it can be updated from there later.
- **Making one:** a small tool that checks a plugin's folder and packs it, a page in the docs, and
  the file attached to SweetFox's and WCO's releases.

## Phone as the remote

Play, pause, seek, volume, next, subtitles, audio track, quality; a pad to move around TV
mode; the phone's keyboard for typing on the TV; browse on the phone and play on the TV; take
over what's on the TV; start a game; controls on the lock screen.

## Order of work

1. Official plugins in Settings.
2. The link: pairing, devices, profiles, progress, the library.
3. The website: browse, play, remote.
4. Jellyfin for converting.
5. The Android app: browse, play, remote.
6. The Android app as a server: its files on the TV and the website.
7. Downloads to the phone, lock screen controls, away and back.
8. The `.tvplugin` file: pack, open on the PC, open on Android.
9. The new plugin standard on both devices, then plugins synced between them.
10. Another Linux PC signed in to the same profile.

Each step is checked on a real phone and the TV before the next.

## Not certain yet

- Whether sending a source plugin's *online* episode to a phone works for every plugin: some
  sites tie a link to the device that asked for it. The PC may have to pass it on.
- A website on the home network has no certificate, so browsers won't keep downloads for
  offline or install it as a full app. Offline is for the Android app.
- Android limits how long an app can serve files in the background. The app has to show a
  notification while it shares.
- The PC has to be awake for the phone to play from it.
