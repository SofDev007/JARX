# JARX: what has been done so far

Last updated 14 Dec 2026. Android 2.4.7+66 (Arcade, Jarvix Slice,
signature) is the LATEST release on GitHub and COMPULSORY
(`<!-- jarx:required -->`), APK only, SHA-256 f406b72b…, tag v2.4.7+66 on
d01e89a. 2.4.6+65 showed a black Slice screen on the phone and was never
released; 66 fixes it. 62, 63 and 64 stay pre-releases. Server 81e6b4b2
(Arcade best-score sync) is live.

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
- Releases: GitHub `SofDev007/JARX` (was `Jaiswal-audio`), tag `v<version>+<build>`. Users update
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

## 2.3.4+62: YouTube songs play again, JARX Rewind, faster Jarvix (12 Dec 2026)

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

Also in 62 (all approved 12 Dec):

- **Search suggestions:** YouTube Music suggestions by default. Everyone on
  iTunes suggestions is switched once; a later manual pick is kept.
- **Silly comparisons** in Your corner: whole numbers only (1-999), kettle
  gone; added Indian movies (3 Idiots, DDLJ, HAHK, Gangs of Wasseypur,
  Baahubali, Lagaan), chai, cooker whistles, board exam, ODI, Test, Rajdhani,
  ISS, sunlight, wedding, Chandrayaan-3, Harry Potter.
- **Jarvix, faster:** each message sends only what it needs (~1.9k tokens
  for chat, ~2.9k for a mix, was ~8k, which filled Groq's free per-minute
  budget after two messages); chat goes to Groq gpt-oss-20b first, mixes
  and how-tos to 120b; then Workers AI, OpenRouter last; 8 s per provider;
  provider and time in the log. The phone shows the reply before it searches
  the song, and reads playlists/stats once per 5 minutes.
- **Jarvix, controls:** "pause", "volume 40", "agla gaana", "sleep in 30
  min", "repeat", "shuffle off", "lyrics" work at once on the phone (no AI).
  The AI can also queue a song, like, add to a playlist, save a mix as a
  playlist, download, open lyrics/equalizer/Your corner/settings, play the
  music video and open Jam. Playlist changes and downloads ask first;
  nothing is ever deleted. Only 62+ apps are offered actions.
- **JARX Rewind** (hidden until the owner switches it on): Home tile
  "Rewind <year>" first in every layout, 1 Dec-7 Jan. Opens with the
  owner's own reverse sound, "Going Back in Time", months ticking back and a
  fast backwards helix of the user's covers. About 20 stories made on the
  phone from play history + listening time: minutes (+ silly comparison),
  guess your #1, top song, top 5, on repeat, artists, month-by-month #1, top
  artist, top 5 artists, languages, moods, time of day, listening age
  (weighted median release year + 17; album year or iTunes, shown only with
  enough data), records (biggest day, streak, first song), new artists, Jam
  (only if used), a Jarvix verdict, a share card + "save your Top 50", and
  features to try next year (Jam there only for people without the Jam
  slide). Tap right/left, hold to pause, share any story as a picture. The
  top 5 songs play behind it from about the chorus. Nothing is uploaded.
  Switch: /admin › App switches › Off / Only me / Everyone. A developer
  build (`--dart-define=JARX_REWIND=true`) always shows it.
- **Playback health + Telegram alarms:** phones send hourly totals of songs
  played / failed per source and plugin version with the error kind (no song
  names). The server checks every hour; a source failing >20% on 3+ phones
  sends the owner a Telegram message (once per 6 h). /admin shows the
  sources with 48 h bars and a "Send test alert" button. Privacy page says
  so. The owner watches yt-dlp and NewPipeExtractor releases on GitHub.

Final 62 round (13 Dec):

- **Christmas snow** behind the admin switch "Christmas" (was "Christmas
  snow"; the app still reads the old answer): a mild
  snowfall over the main tabs (46 flakes, 3 depth layers, positions from the
  time alone so it never stutters, 3 draw calls a frame), fades in, stops
  under the full player, in the background and with reduced animations.
  Owner turns it on 24 Dec. Idea mockups for more Christmas touches:
  `jarx-releases/mockups/christmas` (README there).
- **Jarvix mixes keep their songs:** found songs are saved with the chat, so
  reopening Jarvix no longer searches every old mix again; mixes saved before
  62 show "Tap to load songs".
- **Rewind fixes:** listening age measured against the top 120 songs that
  get a year (the long tail hid it), years fetched in the background while
  the tile shows (iTunes ~20 a minute), "worked out from N songs"; Jams
  counted per year (joined/started + songs heard together) in the synced
  listening stats (only from 62: earlier Jams left no record); every "try
  these" feature opens that feature, Jam always listed.
- **Christmas extras** (same "Christmas" switch, owner picked from the
  mockups): Santa hat on Jarvix, on the Home logo and dropping onto the J in
  the launch animation; Christmas card on Home above Rewind (countdown,
  Merry Christmas 24-26 Dec, New Year 31 Dec/1 Jan, "Christmas Mix" asks
  Jarvix; long press previews the New Year countdown); Jarvix festive
  greeting + chips; shake the phone for a swirl of snow (accelerometer read
  only while snow shows); 11:59 pm 31 Dec: 60-second countdown with
  fireworks, Happy New Year, button to Rewind; **gift a song** (song menu,
  note, share link `<server>/g/<id>`, receiver unwraps a box and plays it;
  server keeps gifts 60 days, 20 a day per user, deleted with the account).
- Developer builds still force Rewind on (`--dart-define=JARX_REWIND=true`);
  the final APK doesn't: Rewind shows by the admin switch.

Server deployed 12 Dec (tables + code) and 13 Dec (snow switch). The
"Christmas" switch rename and gifts (`gifts` table) deployed 13 Dec (a2e2424f).

Before releasing 62 (server already done): upload
plugins ytmusic v7 + ytvideo v8 together with the APK, make 62 compulsory.

## 2.4.7+66: Slice black-screen fix (14 Dec 2026)

Released 14 Dec as Latest + compulsory (owner checked Slice on the phone).
Server deployed 81e6b4b2 so Arcade best scores sync. PR #11 into main.

On the phone, 65's Slice showed only a strip at the top: the game Stack sat
in a loosely sized Scaffold body and shrank to its top bar, so the sky and
game were missing and the bottom now-playing strip ended up under the notch.
Fix: `Stack(fit: StackFit.expand)` and the close/sound row positioned below
the status bar.

## 2.4.6+65: Jarvix Arcade, Jarvix Slice, developer signature (14 Dec 2026)

Built from the approved previews in `jarx-releases/mockups/build65/`.

- **Arcade**: on phones the Jarvix hold menu's "Jarvix Hop" is now
  "Arcade" (NEW chip until opened; desktops keep "Jarvix Hop"). It opens
  `/Explore/Arcade` (`arcade_screen.dart`), a page inside the tabs, so the
  mini player stays. Both games show their best score, and a chip turns the
  shared game sounds on or off.
- **Jarvix Slice** (`jarvix_slice.dart`, logic in `SliceWorld`): swipe
  through vinyls made from the user's own covers (history + Liked; the song
  on air is added and comes round often), pixel notes, J-A-R-X letters and
  a rare golden AJ. The song on air scores x2; J-A-R-X in order gives +20
  (a wrong letter does not advance); combos count up within 0.45 s. A red
  AD costs one of three mini-Jarvix lives and the combo; anything missed
  costs nothing. The trail and pixel sky take the mood colours. Jarvix
  reacts in a bubble; game over shows a roast, covers cut, best combo and
  JARX bonus, then Play again or Arcade. A now-playing strip with
  play/pause sits at the bottom. Raw pointer input, so fast flicks are cut
  as segments.
- **Best scores synced**: `ArcadeScores` keeps Hop's and Slice's best and
  syncs them as the new account kind `arcade` (higher score wins). Server:
  `KIND` now allows `arcade` (test added). Until that server is deployed the
  server skips the kind and scores stay on the phone.
- **Signature** (`dev_signature.dart`, data in `signature_data.dart`): "Arnav
  Jaiswal" in the Mrs Saint Delafield letterforms, written along each
  letter's centre line (Originkit/Componentry strokes) in ivory with a peach
  pen tip, 3 s, once it is on screen; tap or click replays; "Tap to sign
  again" shows once; reduced motion shows it finished. "DEVELOPER · JARX"
  sits under it. Licences (OFL, MIT) in `assets/licenses/`, registered in
  `main()`.
- Tests: `jarvix_slice_test`, `dev_signature_test`, server test for
  `arcade`. Full suite: 391 pass, only the known legacy_migration
  (libisar) failure.

## 14 Dec 2026: 62, 63, 64 on GitHub; Arcade and signature designs

**Releases**
- Left out of commits: machine-specific `.vscode/` settings and the
  Cloudflare cache in `.wrangler/`.
- 64's notes carry `<!-- jarx:required -->` (a52fe5e). Notes for 62-64
  follow the usual format (34ad892).
- APK signatures and SHA-256 checksums checked, playback plugins checked.
  `worktree-build54-remote` pushed (34ad892).
- v2.3.4+62, v2.4.4+63 and v2.4.5+64 published. 64 was first Latest and
  compulsory, then switched to a pre-release because more work is planned.
  All three are pre-releases, so the in-app updater still offers 59 and the
  required marker on 64 does nothing yet.
- Plugins ytmusic v7 and ytvideo v8 are live on the jarx-plugins feed
  (uploaded 13 Dec).

**Jarvix Arcade (design only, mobile only)**
Long-press the Jarvix blob → Arcade → Jarvix Hop or Jarvix Slice. Slice
(from Originkit `Slice_blade for mobile app.txt`): slice musical notes,
vinyl records and JARX letters; red hazards; three lives; combos; high
scores; mood-based swipe trails; pixel-art backgrounds; music keeps playing;
Jarvix reactions and funny game-over lines; J-A-R-X bonus combo; golden AJ
Easter egg.

**Developer signature (design only)**
An animated "Arnav Jaiswal" signature under the developer photo carousel on
About (from Originkit `signature - mob+windows.txt`). It writes itself when
it comes into view, replays on tap or click, warm ivory with a soft glow,
on phone and Windows.

Codex's previews: `JARX-concepts/` (main checkout, not in git).

**Redesign for 2.4.6+65 (14 Dec, awaiting approval, no code yet)**
Previews: `jarx-releases/mockups/build65/` (01-arcade.png, 02-signature.png,
arcade.html, signature.html; `signature.html?live` animates).
- Hold menu "Jarvix Hop" becomes "Arcade" (NEW chip), opening an Arcade page
  with Hop and Slice and their best scores; the mini player stays.
- Slice cuts the user's own song covers as vinyl records (Hop also uses
  their songs), pixel notes, J-A-R-X letters (collect all four for a bonus)
  and a rare gold "AJ". The hazard is a red "AD" block, since JARX has no
  ads; cutting one costs one of three mini-Jarvix lives. Missed items cost
  nothing. Cutting the cover of the song that is playing scores double.
  Trail and pixel sky follow the mood colours. Game over shows a Jarvix
  roast and the run's stats.
- Signature uses the real Mrs Saint Delafield letterforms and their
  centre-line strokes from the Originkit file (OFL font, MIT code), ivory ink
  with a peach pen tip. It writes once when it comes into view; tap or
  click replays it. "DEVELOPER · JARX" sits under it instead of a second
  typed name.

## 2.4.9+68-MOM: JARX for Mummy fixes (25 Dec 2026)

Installed 2.4.8+67-MOM on Mummy's phone (Samsung M34, over 1.0.0+31, data kept); her first test asked for:
- **Play video for YouTube Music songs** (MOM only): `hasVideo` also takes ytmusic tracks with an 11-character id;
  the video still comes from the YouTube Video plugin. Main app unchanged (YouTube Video songs only).
- **Voice search in Latin letters**: the phone recognizer listens in `en-IN` (was `hi-IN`, which gave Devanagari
  that YouTube Music can't find); anything still in Devanagari (Whisper fallback) goes through `romanize()`
  in `voice_search.dart`.
- **JioSaavn chip hidden in Search** (MOM only): developer page checkbox "Show JioSaavn in Search", off by
  default (`MomJioSaavnChip`, setting `momShowJioSaavn`). The JioSaavn fallback for songs YouTube can't play is untouched.
- Not changed (by design, explained to the owner): "See all my songs" shows only after 20+ counted songs; snow
  needs her signed in and the admin "Christmas" switch on for her.
- Version 2.4.9-MOM+68, APK `jarx_mom_v2.4.9+68_arm64-v8a.apk`. Next main build = 2.4.10+69.

## 2.4.8+67-MOM: JARX for Mummy (22 Dec 2026)

Built, NOT installed, pushed, deployed or released (waiting for the owner).
Branch `worktree-mom` (folder `.claude/worktrees/mom`), from 2.4.7+66.
One codebase: everything MOM-only checks `kMomEdition`
(`lib/core/edition.dart`, `--dart-define=JARX_EDITION=mom`); the main app
behaves as before. Build: `flutter build apk --release --target-platform
android-arm64 --build-number 67 --dart-define=JARX_EDITION=mom`, versionName
`2.4.8-MOM`. Spec: memory `mom-edition-spec`; Home preview
`jarx-releases/mockups/mom/home-preview.html`.

- **Home** (`home_views/mom_home.dart`): "Good morning/afternoon/evening/
  night, Mummy." + "Radhe Radhe 🙏"; the Pulse Jump back in card; "Mummy's
  songs" = her top 20 as 16:9 cards (i.ytimg hqdefault, album art for
  others), two per row, rank, length; "See all my songs" → "All my songs";
  hold → "Don't show this here" (Home only). New phone: "Songs for you,
  mummy" = Liked, then a YouTube Music search for old songs in her first-run
  language. No layout picker (first run and Settings), no plugin Home rows.
- **Play counts** (`services/mom_plays.dart`): counted after 30 s
  (RecentlyPlayedTracker), last 45 days count 1, older 0.35; family-link
  songs don't count. Stored in settings `momPlays1` / `momHidden1`.
- **Search:** pink mic on the right in the box. Voice = Android's
  recognizer (MainActivity `listen`), else a 6 s recording (`recordStart` /
  `recordStop`) sent to `POST /ai/transcribe` (Groq Whisper, counts against
  the daily AI limit). Every new search starts on YouTube Music; a source
  chip is for that search only, not saved. YouTube results = big cards.
- **Item 9** (owner's wording): removing from the queue asks "Mummy, remove
  this song from the list?" Yes / No (`widgets/mom_ask.dart`), no Undo. Not
  asked on Next.
- **No tips:** Tips.offer, the Christmas shake tip and the update tour are
  off. **Silent updates:** no What's new, no update pop-up, no plugin
  snackbars; a compulsory update opens the bell page directly.
- **Jarvix:** `{name}` = "mummy"; the app sends `mummy: true` and the server
  adds MUMMY_RULE (only "mummy", creator Arnav).
- **Own update channel:** MOM sees only release files with "mom" in the name
  (`isMomApk`), the main app never sees them. Tag `v2.4.8-mom+67`,
  APK `jarx_mom_v2.4.8+67_arm64-v8a.apk`. Next main build = 2.4.10+69 (68 went to MOM 2.4.9).
  MOM file names must start with `jarx_mom_` and never contain "android" (66 and older take any "android" file as their update).
- **Family link** (all editions, server `server/src/family.js`, migration
  `0005_family.sql`): /admin › Family links a JARX user by email; they get
  "Arnav wants to link to your phone" (Allow / Not now); Settings › Account
  shows "Linked to Arnav" with Unlink. Linked phones join the owner's remote
  room: they see only their own phones, can't command or rename the owner's
  (server drops it), and the owner's commands say "Arnav played X for you,
  mummy". Needs the D1 migration + server deploy (not done).
- Kept as in the main app: device sheet, Jam, first run, bottom bar, mini and
  full player, Rewind / Christmas / birthday / Arcade.

## 2.4.5+64 shake tip fix and phone approval (14 Dec 2026)

The shake tip now follows the Home card directly. The old tip oscillated
between 240 and 0 logical pixels in the regression test. The fixed tip held
at 240 for 120 frames at each of three widths and followed scrolling.
About → tap the version seven times → Replay Shake Tip opens a separate
preview with Replay and Simulate one shake. It leaves normal tip completion
alone, even when Christmas is off.

The owner confirmed the jitter was gone on the realme 5 Pro. The signed
updated+64 APK became `jarx_android_v2.4.5+64_arm64-v8a.apk` without a rebuild.
The installed and official APKs match the [build 64 checksum](releases/v2.4.5+64.md).
The previous APK is archived with the suffix `.pre-jitter-fix.bak`.

## 2.4.5+64: birthday wish, Rewind until 31 Jan (14 Dec 2026)

The approved build also includes the admin console changes and "Message from Boss".

- **Rewind until 31 Jan**: phones show Rewind from 1 Dec to the admin's new
  switch "Rewind shows until" (31 Jan default, 7 Jan, 28 Feb; server
  `rewindUntil`, sent as is). Phones on 63 or older still stop on 7 Jan.
- **Birthday**: asked once (a third first-run page "When's your birthday?",
  or a one-time sheet on Home for people who already use JARX; "Not now"
  never asks again), changed or removed in Settings › Account (shows day and
  month only). Kept on the account: server column `users.birthday`
  ('YYYY-MM-DD', migration 0004), `PUT /me/birthday`, sent back with `/me`,
  so every phone of theirs knows it; dropped with the account (and from a
  ban's bare record).
- **On the day**: at 00:00 the phone itself shows "Happy birthday, <name>! 🎂"
  (`BirthdayAlarm.kt`: exact alarm, booked again after reboot, update or clock
  change; no internet needed; tap opens JARX). The Birthday page (balloons,
  confetti) leads the Home card, and Jarvix wishes them once that day.
  29 Feb is wished on 28 Feb in other years. Developer hook:
  `Birthday.testNotification()` fires the real wish in 60 s.
- Tests: birthday_test (dates, 29 Feb, card order, saved account), rewind
  end dates, server (birthday checks, rewindUntil).
- Server: 0003 then 0004 ran on the live D1 database and the combined
  server is deployed (version ffc7520f, 14 Dec; backup
  jarx-releases/db-backups/jarx_before_64_20261214_0108.sql).

## 2.4.4+63: YouTube playback fixes + Christmas round (13-14 Dec 2026)

**Status: done.** Installed on the owner's phone 14 Dec (commit 80b76e8,
APK sha 9482d1c0) and signed off by the owner ("63 is done and dusted").
Not pushed or released yet; release planned 21-25 Dec with Rewind.

Version 2.4.4+63 (set by the owner). Already on the branch, phone-verified
13 Dec with a test APK of 63 (no Christmas round yet):

- **SSRF guard** (0b77c17, 9161db1): a plugin's HLS playlist can't point the
  song cache's local server at the phone or the home network; pieces must
  come from the playlist's own site, redirects checked.
- **Video with no sound** (0eb28f6): one stalled YouTube piece left the song
  "loading" at 0:00 for ever while the muted video played on. Each piece now
  has 8 s and 3 tries; the video waits while the song loads or buffers.
- **Long videos never started** (20c8b37, cdbb4f3): the song cache joined
  every HLS piece before playing; a 51-minute video (586 pieces) took longer
  than mpv's 15 s wait and the app grew to ~925 MB. Now the pieces are served
  as a Matroska file built on the fly (`lib/services/player/hls_mkv.dart`):
  fixed slot per piece sized from the playlist, Void padding, Cues at the end,
  so the length is exact and a seek jumps straight to its piece. Playlists
  with nonsense piece lengths are refused. A song played to the end is still
  kept in the song cache (as plain AAC).
- Phone check: "Delhi Food Hunt" (51:44) played in ~3 s with video and sound,
  seek to 40:00 in ~1 s, memory 346 MB (was 925); "Laila Se Badla Leliya"
  (25:39) past 1 min, seek to 12:50 and back to 3:20; YouTube song "NO SNITCHING"
  (2:43) past 1:12, seek to 1:50, memory 354 MB.

Christmas round (owner's notes C1-C8, previews in
jarx-releases/mockups/home-card-63):

- **C1 edge lighting**: the glow follows the screen's own edge (radius 10,
  drawn on the edge so it falls inwards), even on all four sides.
- **C2/C8 one Home card** (`christmas/home_card.dart`): Rewind and Christmas /
  New Year are pages of one sticky stacked slider (next page stacked behind,
  spring snap with a small bounce, rubber band at the ends, dots), moving on
  every 30 s until touched. Text by date: "Christmas in N days" (one less each
  day), 24-26 "Merry Christmas" + Christmas Mix, 27-30 "2027 in N days",
  31 "Last night of 2026", 1 Jan "Happy New Year!", from 2 Jan
  "Happy New Year 2027" + New Year Mix until the switch is turned off (year
  never hard-coded). Order: Rewind first until 26 Dec, New Year first from
  27 Dec; new admin switch "Home card: which page first" (Auto / Rewind first /
  Christmas-New Year first), server FLAGS.homeCardOrder sent as is.
- **C7 fairy lights** (`christmas/fairy_lights.dart`): 18 bulbs (cap, glass,
  shine, glow) in three swags over the card, twinkling; a tapped bulb is bright
  for 2 s then fades over 1.5 s, in the order touched; a finger run along the
  string lights them one after another. No dot-lights on the card any more.
- **C3 snow only on** Home, the Library tab itself and Search while typing
  (stops when results show). Not in playlists, offline, local music, player.
- **C4 gift sheet**: "Wrap it & send" stays above the Android nav bar.
- **C5 shake tip** (`christmas/shake_tip.dart`): candy-cane bubble floating
  under the card (no layout push, Home only). Tip 1 "Shake your phone twice to
  make it snow"; after one shake tip 2 "Want more snow? Shake your phone".
  Shown each app start until the person has made it snow once.
- **Shake storm** (`snowfall.dart`, copied 1:1 from shake-tip.html): two shakes
  within 1.5 s → ~420 fast flakes (240-400 dp/s) pile on the top edges of the
  Home card and the screen bottom (max 14 dp, 3 dp columns); shaking on → +90
  flakes each, pile capped; pile holds 5 s after the 2.5 s build-up after the
  last shake, fades in 1.6 s; max 15 s, then mild snow; a new storm only after
  3 s without shaking.
- **C6 logo hat**: taller Home bar while Christmas is on, so the hat's tip shows.
- **Rewind minimum**: 5 hours and 20 different songs (owner confirmed 14 Dec).

Tests: christmas_test (dates, page order, bulb fade), snowfall_test (where snow
falls, shake rules, pile cap), server test (homeCardOrder). Server deployed
14 Dec (version 70e1c23c). Before releasing: upload plugins ytmusic v7 + ytvideo v8 with
the APK.

## 2.4.5+64: admin console round (14 Dec 2026)

Owner's 4 asks, plus a console redesign (ui-ux-pro-max: dark dashboard, Fira
Sans/Fira Code, JARX orange, SVG icons, pages per hash link, works on a phone):

- **Users**: banned and waiting people leave "All" 3 days after it happened
  (new `users.status_at`; old bans count from the migration day, waiting
  people from when they joined); still in their own tabs.
- **Switches**: Rewind and Christmas get "Chosen people" with a pick list
  (`app_flags '<name>:users'`); the owner always sees them. Phones still
  apply Rewind's dates and 5 h / 20 songs.
- **Health**: verdict per source (Working fine / Some problems / Broken),
  a sentence summary, hourly bars, and "By phone": person, phone name, app and
  plugin versions, played/failed, reasons in plain words. The phone name
  comes from the sign-in (no app change); older rows say "phone not known".
- **Problems** and **Jarvix replies** on their own pages, with who sent them
  (photo, name, email, phone, app) and "Message them".
- **Messages**: the owner writes to anyone (plain text, 500 characters, live
  preview); the app gets them on start and every return (GET /inbox) and shows
  "Message from Boss" in the bell (yellow card); the bell glows yellow
  (breathing) and shakes every 4 s until opened; then POST /inbox/seen and the
  console shows Sent → Delivered → Seen. Leaving the bell keeps boss messages;
  the broom clears everything.
- Server: `server/src/admin_page.js` (console), migration
  `0003_admin_round.sql` (run once on live D1 before deploying).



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
