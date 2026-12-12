# JARX: what has been done so far

Last updated: 12 Dec 2026 (2.3.4+62 code changes: YouTube songs play again; not built yet).

JARX ("Jaiswal Audio Response eXperience") is this BloomeeTunes fork, turned
into its own app one build at a time. Each build is checked on the phone
before it is pushed or released. The full notes for every released build are
in `docs/releases/`; this page is the short history in one place.

Where things live:

- Code: `worktree-build54-remote` (folder `.claude/worktrees/build54-remote`)
  holds everything up to 2.2.9+54 (and 55 on top). `worktree-build45` (folder
  `.claude/worktrees/dev-suggestions`) has up to 53 plus the landscape-video
  commit that became 55. `main` is still at build 36 + one
  server fix (2d997b5).
- APKs: `D:\VSC Practise\jarx-releases\` (signed with key `2ca44331`, backup
  in `jarx-releases/signing-backup`).
- Releases: GitHub `Jaiswal-audio`, tag `v<version>+<build>`. Users update
  through the in-app updater.

## Builds 1–34: from Bloomee to JARX

- **Rebrand:** Bloomee name and branding removed from what users see; JARX
  name, icon and launch animation (`docs/device-test-jarx-launch.md`).
  The internal rename of code names is planned but not done
  (`docs/internal-rename-plan.md`).
- **Playback and sources:** JioSaavn and faster search
  (`docs/jiosaavn-and-search-plan.md`), equalizer (`docs/equalizer-plan.md`),
  offline song downloads, plugin system (YouTube, YouTube Video and other
  plugins downloaded and kept up to date by JARX).
- **Recommendations:** Layer 1 (taste from what you play) and Layer 2 (learns
  from replays and playlist adds, shows why a song was suggested), build 30.
  Layer 3 is "later, only if needed" (`docs/recommendations-v2-plan.md`).
- **Look and feel:** visualizer options (23), animations, swipe-to-queue and
  "Do not suggest this song" (25), playlist info sheet clean-up (32).
- **Fixes:** YouTube Video plugin "Could not find decipher function" (29),
  slow "No Downloads" on start with many downloads (28), plugin update needing
  a restart (24).
- **Security (33):** Last.fm removed, cleartext traffic and backups blocked,
  plugin downloads verified.
- **V2 starts (34):** Google sign-up and login through Cloudflare
  (`docs/v2-plan.md`).

## Builds 35–44: accounts, updates, video, Jarvix

| Build | Version | What it added |
|---|---|---|
| 35 | 2.0.0 | Sync between phones, owner approves new users, update notices |
| 36 | 2.0.0 | In-app updater, "what's new since your version", server security fixes |
| 37 | 2.0.0 | Queue order fix, earlier suggestions, compulsory updates with a bell tour |
| 38 | 2.0.0 | Smart shuffle, song cache, switch account |
| 39 | 2.0.0 | Play the music video in the player |
| 40 | 2.0.0 | Clearer update notices, bell clean-up, in-app update everywhere |
| 41 | 2.0.0 | 1080p music video, full-screen captions and controls, tap-to-sync lyrics |
| 42 | 2.0.0 | Your corner (listening time, top artists), first-run flow, tips, playlist downloads with progress, faster sync |
| 43 | 2.1.5 | Jarvix AI music buddy, tips tour, Settings › Jarvix, admin console |
| 44 | 2.1.6 | Required update; 5-second edge glow when the Jarvix chat opens; shorter update notices |

Server work alongside: bans survive account deletion, phone cap checked inside
the write, AI report cap (20 a day per person), only the owner's sign-in can
be the admin page.

## Builds 45–59: queue, player, Jarvix, game, phone control

Build 45 was installed for testing but never released; 46–49 were test
rounds on the phone. Builds 50–53 were released as compulsory updates.

| Build | Version | What it added |
|---|---|---|
| 45–49 | 2.1.7–2.2.4 | Jarvix message times; Smart shuffle every 2 songs with its own icon; Jarvix bubble on tablets; tips only for new users ("Don't show tips"); blocked play says why with "Click here" |
| 50 | 2.2.5 | Queued songs always play next (first in, first out); new player layout (Queue button, Repeat in the main row, sleep timer top left, lyric line opens lyrics); "where it's playing" device bar |
| 51 | 2.2.6 | Report a problem (Settings), straight to the developer with version and phone model |
| 52 | 2.2.7 | Ask Jarvix "how do I…" and get the steps plus a "Watch how" video |
| 53 | 2.2.8 | Control JARX on your other phone from the device bar; Jarvix Hop game for everyone (hold the Jarvix bubble); offline search through downloaded songs |
| 54 | 2.2.9 | Other phones in full: play anything on them (Control mode), live progress + seek, each phone's media volume, Move music here, rename phones, messages on the controlled phone; "On this phone" and the speaker picker removed |
| 55 | 2.2.10 | Full-screen video: double-tap ±10 s, the next song's own video, queue beside the video |
| 56 | 2.2.11 | Songs vs videos (Your corner "Top watched videos", suggestions kept apart), YouTube results with their own 16:9 picture + length + Music/Video tag, "YouTube Video" → "YouTube", smoother music video (seek follows at once, less stutter); plugin ytvideo v7 |
| 57 | 2.2.12 | Jam: listen together (any accounts, up to 8 phones) with link + QR + scan; video keeps playing under the notification panel |
| 58 | 2.3.2 | Jam: host lets people in (animated request/waiting/joined), join by typing the code, shared Jam Queue (Up Next = "Jam Queue", queue edits shared, who added what), no autoplay when starting a Jam; fix: the phone that picked a song kept the old one |
| 59 | 2.3.3 | Jam fixes: links no longer open "Page Not Found" (Flutter deep linking off), queued songs play right after the current one in a Jam, code box above the keyboard; Jam Queue section removed from the Jam sheet; updater only counts releases with a file for this device (APK for phones, `windows` installer for the laptop) |

## 2.3.4+62: YouTube songs play again (12 Dec 2026, code only, not built)

Build 60 is the laptop app and 61 is kept for the laptop change list, so the
next phone build is 62.

What broke: since early Dec 2026 YouTube wants a "proof of origin" token. The
ANDROID client gives only scrambled (cipher) links and the IOS client's links
serve just the first ~1 MB, then 403. mpv asks for the whole file, got the
403 text, and failed ("Playback issue detected"); only songs already in the
song cache played.

Fix:

- Plugins ytmusic v7 and ytvideo v8 get songs from the VISIONOS client's
  HLS playlist: audio only, itag 234 (~128 kbps AAC, "High") and 233 (~48
  kbps, "Low"), full length, no token needed (needs visitorData). The old
  clients stay as the fallback. Built files + updated plugin list:
  `jarx-releases/plugins-62` (not uploaded yet).
- App: HLS songs skip the song cache (a playlist's links expire in ~6 h); the
  song cache never saves a playlist.
- App: when a song breaks, the other-source search tries JioSaavn on its own
  first, YouTube copies only when JioSaavn has nothing; that search gets 30 s
  instead of 15.
- App: downloads of HLS songs fetch every piece, drop each piece's ID3 tag
  and join them into one `.aac` file (Rust, `transfer.rs`). An HLS download
  that is paused starts over.

## How phone control works (54)

One Cloudflare Durable Object per account (`server/src/remote.js`) keeps a
WebSocket per phone with JARX open. Phones send their state (song, position,
volume) only when it changes; commands (play, pause, next, previous, seek,
volume, load a queue, add to queue, move here) go straight to the named
phone. In Control mode `BloomeeMusicPlayer` sends what it would play to the
other phone instead (`RemoteControl.controlling`). Phone names are stored per
phone model in the object. Nothing is polled over the network.

## Build 55 (2.2.10): full-screen video

Full-screen (landscape) music video:

- **Double-tap to skip:** right half +10 s, left half −10 s, adds up when you
  keep tapping, like YouTube. Only works in landscape.
- **Next song's video:** when the song changes in full screen, the new
  song's video plays (before, the previous song's video kept playing). If
  the new song has no video, or it can't load, JARX goes back to the normal
  portrait player.
- **Queue in full screen:** a Queue button (top right, before Settings: the
  recommended spot, waiting for the owner's choice). The queue slides in on
  the right and the video shrinks beside it; Back or Queue closes it. No
  blur, and the list is built ahead, so it stays smooth on older phones.
- Picture of both button spots: `jarx-releases/mockups/landscape-queue-54.png (made when this was build 54)`.

Why the wrong video played: full screen only showed the video loaded by the
player screen behind it. That screen sits inside a `LayoutBuilder`, which
(from Flutter 3.24) rebuilds only during layout, and a screen hidden behind
full screen is never laid out. So it never switched songs. Full screen now
loads each song's video itself. The video is handed over between the two
players (`PlayerVideo.putDown` / `pickUp`), so going in or out of full screen
never reloads it.

## How songs and videos are told apart (56)

`lib/services/media_kind.dart`: YouTube Music, JioSaavn and files are songs
(unless over 20 minutes). YouTube (ytvideo) videos use YouTube's own
category, asked once per video from plugin v7 with `"<id>#category"` (the
plugin answers it as the album, id `yt-category`; plain ids are unchanged so
older apps never see it) and kept in the setting `ytCategories1`. Until it is
known: over 15 minutes = video, music words in the title or a music channel =
song. Your corner keeps videos in `ListeningStats.videos`; the ranker only
keeps candidates of the seed's kind; Home "For you" is songs only. Plugin v7
also gives video tracks their own 16:9 thumbnail (it used to pick the
channel's avatar). Mom's edition (build:MOM) will show YouTube results as big
cards (option B of `jarx-releases/mockups/youtube-thumbnails-56.png`).

## How Jam works (57)

`server/src/jam.js`: POST /jam makes a 6-letter code and a room (Durable
Object `JamRoom`, host = the account that made it); GET /jam/<code>
(WebSocket, signed in) joins it. The room keeps the queue (up to 150 songs),
the song index, play/pause, position and the time of that position; every
action (load, play, pause, seek, next, prev, add, playNext) changes it and is
sent to every phone, the sender too. `lib/services/jam.dart` (JamSession)
sends the player's actions there (BloomeeMusicPlayer `_away*`, shared with
54's Control mode) and follows the room (same song, play/pause, within 2 s;
checked again every 10 s). From 58: a joiner waits ('pending') until the host approves (remembered per account as `ok:<uid>`); the phone compares the room's song with the song actually playing (`mediaItem`), not the queue's current one; 'queue' messages change the Jam Queue without touching playback; added songs carry `by`. Links: `<server>/j/<code>` (Android app link,
verified by `/.well-known/assetlinks.json`; `jarx://jam/<code>` as a
fallback); the QR is drawn with the `qr` package; the camera is Google's code
scanner (Play services, no camera permission).

## Planned / later

- Owner-only music-video download (never for users).
- V2 listening stats corner: top artists, minutes listened, silly comparisons.
- Alexa remote: "Alexa, ask JARX to play X", the phone plays it.
- iOS (free, unsigned IPA) after Android is complete, then web.
- GPL-3.0 relicense: needs written agreement and contributor clean-up first.
- Security audit after v1 (cleartext, backups and plugin checks done in 33).
- Jarvix persona: language rule, creator, full forms, comebacks.
- Push notifications (FCM): proposal only (`docs/push-notifications-plan.md`).
- Later ideas: show the other phone's queue in Control mode; Jam: show the shared queue to everyone.
