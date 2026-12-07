# Getting a Steam Web API key

You don't need this for Steam to work in TV mode. Your games, playing them, updates,
achievements on each game's page, trailers, screenshots, news and patch notes, the Steam
Deck rating and your wishlist all work without it.

The key adds three things:

- **Friends on Home**: who's online and what they're playing, in a small card on Home.
- **Every game you own** in Games, not only the ones installed or played on this PC.
  Pick one that isn't installed and press Install.
- **Every achievement** on a game's page, not only your latest and the next ones to get.

The key is free and it's yours. It stays in `~/.config/caelestia/tv-mode.json` on your
computer, is only ever sent to Steam (`api.steampowered.com`), and isn't included when
you export your settings.

## Steps

1. Open [steamcommunity.com/dev/apikey](https://steamcommunity.com/dev/apikey) and sign in
   with your Steam account.
2. Steam asks for a **domain name**. You don't need one: type anything, like `localhost`.
3. Tick the box to agree to the Steam Web API terms and press **Register**.
4. Steam may ask you to confirm in the Steam app on your phone (Steam Guard). Confirm it.
5. The page now shows your **Key**: 32 letters and numbers. Copy it.
6. Paste it into TV mode, in either place:
   - in TV mode: your picture → **Settings** → the **Games** tab → **Steam Web API key**
   - on the desktop: *Settings → Display & Sound → TV Mode → Games → Steam Web API key*

Friends show up on Home within a couple of minutes, and the games you own the next time
the library refreshes (closing and opening TV mode does it straight away).

If Steam says you can't get a key, your account is a *limited* one: Steam only gives keys
to accounts that have spent at least $5 in the Steam store.

## Make your profile public

The key can only read what your profile shows. In Steam: your name at the top → **Profile**
→ **Edit Profile** → **Privacy Settings**, then set:

| Setting | For |
|---|---|
| My profile: **Public** | everything below |
| Game details: **Public** | every game you own, every achievement, and your wishlist |
| Friends List: **Public** | friends on Home |

If friends don't show up, Settings → Games says when your friends list is private.

## More than one Steam account

Each profile uses the Steam accounts it plays on (Settings → Profile). One key is enough
for all of them: a key isn't tied to the account that made it, but each account's own
profile still has to be public.

## Turning things off

In Settings → Games: **Friends playing, on Home** and **Wishlist, in Games** can each be
switched off. Clearing the key turns off everything that needs it.

If you think someone else has your key, go back to
[steamcommunity.com/dev/apikey](https://steamcommunity.com/dev/apikey) and press
**Revoke My Steam Web API Key**, then make a new one.

---
[← Docs](README.md)
