// Jarvix controls (2.3.4+62): what Jarvix may do in the app. Two ways in:
// quick commands typed in the chat ("pause", "volume 40", "agla gaana"),
// done on the phone at once without asking the AI, and the "actions" the AI
// sends back (server/src/ai.js ACTIONS, checked there and again here).
// Nothing here deletes anything; playlist changes and downloads ask first.

import 'dart:developer';

import 'package:Bloomee/blocs/downloader/cubit/downloader_cubit.dart';
import 'package:Bloomee/blocs/library/cubit/library_items_cubit.dart';
import 'package:Bloomee/blocs/timer/timer_bloc.dart';
import 'package:Bloomee/core/adapters/track_adapter.dart';
import 'package:Bloomee/routes/app_router.dart';
import 'package:Bloomee/screens/screen/home_views/setting_view.dart';
import 'package:Bloomee/screens/screen/home_views/your_corner_view.dart';
import 'package:Bloomee/screens/screen/player_views/equalizer_view.dart';
import 'package:Bloomee/screens/screen/player_views/fullscreen_lyrics_view.dart';
import 'package:Bloomee/screens/widgets/jam_widgets.dart';
import 'package:Bloomee/services/ai/saathi.dart';
import 'package:Bloomee/services/audio_service_initializer.dart';
import 'package:Bloomee/services/db/dao/playlist_dao.dart';
import 'package:Bloomee/services/db/dao/track_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/services/player/player_engine.dart' show LoopMode;
import 'package:Bloomee/services/remote_control.dart' show MediaVolume;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

typedef JarvixAction = Map<String, Object>;

final _quick = <RegExp, JarvixAction Function(RegExpMatch)>{
  RegExp(r'^(?:pause|stop|ruko|ruk ja|band karo|pause karo|stop karo)(?: it| the music| music| the song| song| gaana| gana)?$'):
      (_) => {'do': 'pause'},
  RegExp(r'^(?:resume|continue|unpause|play again|chalu karo|resume karo|wapas chalao)$'):
      (_) => {'do': 'resume'},
  RegExp(r'^(?:next|skip|next song|skip (?:this|it|this song|song)|agla|agla gaana|agla gana|next karo|skip karo)$'):
      (_) => {'do': 'next'},
  RegExp(r'^(?:previous|prev|previous song|last song|go back|pichla|pichla gaana|pichla gana)$'):
      (_) => {'do': 'previous'},
  RegExp(r'^(?:set )?(?:the )?volume (?:to )?(\d{1,3}) ?%?(?: karo| kar do)?$'):
      (m) => {'do': 'volume', 'percent': int.parse(m[1]!).clamp(0, 100)},
  RegExp(r'^(?:like|like (?:this|it|this song)|like karo|i love this song)$'):
      (_) => {'do': 'like'},
  RegExp(r'^(?:repeat|repeat (?:this|this song|one)|loop|loop (?:this|this song))$'):
      (_) => {'do': 'repeat', 'mode': 'one'},
  RegExp(r'^(?:repeat all|loop all)$'): (_) => {'do': 'repeat', 'mode': 'all'},
  RegExp(r'^(?:repeat off|stop repeat|stop repeating|no repeat)$'):
      (_) => {'do': 'repeat', 'mode': 'off'},
  RegExp(r'^(?:shuffle|shuffle on)$'): (_) => {'do': 'shuffle', 'on': true},
  RegExp(r'^(?:shuffle off|stop shuffle|no shuffle)$'):
      (_) => {'do': 'shuffle', 'on': false},
  RegExp(r'^(?:sleep timer|sleep|stop (?:music|playing|the music)|stop) (?:in |after |for )?(\d{1,3}) ?(?:min|mins|minute|minutes|m)$'):
      (m) => {'do': 'sleep', 'minutes': int.parse(m[1]!)},
  RegExp(r'^(?:sleep timer off|cancel (?:the )?sleep timer|stop (?:the )?sleep timer)$'):
      (_) => {'do': 'sleep', 'minutes': 0},
  RegExp(r'^(?:show |open )?(?:the )?lyrics(?: dikhao)?$'):
      (_) => {'do': 'open', 'screen': 'lyrics'},
  RegExp(r'^(?:show |open )?(?:the )?(?:equali[sz]er|eq)$'):
      (_) => {'do': 'open', 'screen': 'equalizer'},
};

/// The player command [text] is, when it is only that ("pause", "volume
/// 40", "agla gaana"): done on the phone at once, no AI needed.
JarvixAction? quickCommand(String text) {
  final t = text
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'^(?:please |pls |jarvix,? )'), '')
      .replaceAll(RegExp(r'[\s.!?]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  for (final e in _quick.entries) {
    final m = e.key.firstMatch(t);
    if (m != null) return e.value(m);
  }
  return null;
}

/// What the chat says after a quick command worked.
String doneLine(JarvixAction a) => switch (a['do']) {
      'pause' => 'Paused. ⏸',
      'resume' => 'Back on. ▶',
      'next' => 'Skipping. ⏭',
      'previous' => 'Going back. ⏮',
      'volume' => 'Volume at ${a['percent']}%. 🔊',
      'like' => 'Liked. ❤️',
      'repeat' => switch (a['mode']) {
          'one' => 'Repeating this one. 🔂',
          'all' => 'Repeating the queue. 🔁',
          _ => 'Repeat off.',
        },
      'shuffle' => a['on'] == true ? 'Shuffle on. 🔀' : 'Shuffle off.',
      'sleep' => a['minutes'] == 0
          ? 'Sleep timer off.'
          : 'Music stops in ${a['minutes']} minutes. 😴',
      _ => 'Done. 👍',
    };

BuildContext? get _ctx => AppRouter.globalRouterKey.currentContext;

Future<bool> _sure(String question) async {
  final ctx = _ctx;
  if (ctx == null) return false;
  return await showDialog<bool>(
        context: ctx,
        builder: (c) => AlertDialog(
          content: Text(question),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('No')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Yes')),
          ],
        ),
      ) ??
      false;
}

void _push(Widget page) {
  final ctx = _ctx;
  if (ctx != null) {
    Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => page));
  }
}

/// A user playlist named like [name] (any case), else [name] made new.
Future<String> _playlistNamed(String name) async {
  final trackDao = TrackDAO(DBProvider.db);
  final dao = PlaylistDAO(DBProvider.db, trackDao);
  final want = name.trim().toLowerCase();
  if (want == 'liked' || want == 'liked songs') return PlaylistDAO.likedPlaylist;
  for (final have in (await dao.getAllPlaylists()).map((p) => p.name)) {
    if (have.toLowerCase() == want) return have;
  }
  await dao.ensurePlaylist(name.trim());
  return name.trim();
}

/// Does [a]. Returns a line for the chat when it couldn't (or when there's
/// something to tell), null when it went fine. [mix]: the latest mix in
/// the chat, for saveMix.
Future<String?> runAction(JarvixAction a, {SaathiMix? mix}) async {
  try {
    final player = await PlayerInitializer().getBloomeeMusicPlayer();
    final media = player.mediaItem.valueOrNull;
    final now = media == null ? null : mediaItemToTrack(media);
    const nothing = 'Nothing is playing right now.';
    int n(String k) => (a[k] as num?)?.toInt() ?? 0;
    switch (a['do']) {
      case 'pause':
        await player.pause();
      case 'resume':
        if (now == null) return nothing;
        await player.play();
      case 'next':
        await player.skipToNext();
      case 'previous':
        await player.skipToPrevious();
      case 'seek':
        if (now == null) return nothing;
        await player.seek(Duration(seconds: n('seconds')));
      case 'volume':
        if (await MediaVolume.set(n('percent').clamp(0, 100)) == null) {
          return "Couldn't change the volume here; use the volume buttons.";
        }
      case 'repeat':
        player.setLoopMode(switch (a['mode']) {
          'one' => LoopMode.one,
          'all' => LoopMode.all,
          _ => LoopMode.off,
        });
      case 'shuffle':
        await player.shuffle(a['on'] == true);
      case 'sleep':
        final timer = _ctx?.read<TimerBloc>();
        if (timer == null) return null;
        final m = n('minutes').clamp(0, 600);
        timer.add(m == 0
            ? const TimerStopped()
            : TimerStarted(duration: m * 60));
      case 'queue':
        final t = await Saathi.instance
            .findOne(MixSong('${a['title'] ?? ''}', '${a['artist'] ?? ''}'));
        if (t == null) return "Couldn't find \"${a['title']}\" to queue.";
        if (a['next'] == true) {
          await player.addPlayNextTrack(t);
        } else {
          await player.addQueueTrack(t);
        }
        return a['next'] == true
            ? '${t.title} plays next. ⏭'
            : '${t.title} added to the queue.';
      case 'like':
        if (now == null) return nothing;
        await _ctx?.read<LibraryItemsCubit>().setTrackLiked(now, true);
      case 'addToPlaylist':
        if (now == null) return nothing;
        final name = await _playlistNamed('${a['playlist']}');
        if (!await _sure('Add "${now.title}" to "$name"?')) return 'Okay, left it.';
        await _ctx
            ?.read<LibraryItemsCubit>()
            .addToPlaylist(now, name, showSnackbar: false);
        return 'Added ${now.title} to "$name". ✅';
      case 'saveMix':
        if (mix == null) return 'Ask me for a mix first, then I can save it.';
        final tracks = await Saathi.instance.findSongs(mix);
        if (tracks.isEmpty) return "Couldn't find the mix's songs to save.";
        final want = '${a['playlist'] ?? ''}'.trim();
        final name = await _playlistNamed(want.isEmpty ? mix.title : want);
        if (!await _sure('Save ${tracks.length} songs of "${mix.title}" to "$name"?')) {
          return 'Okay, not saved.';
        }
        final lib = _ctx?.read<LibraryItemsCubit>();
        for (final t in tracks) {
          await lib?.addToPlaylist(t, name, showSnackbar: false);
        }
        return 'Saved ${tracks.length} songs to "$name". ✅';
      case 'download':
        if (now == null) return nothing;
        if (!await _sure('Download "${now.title}"?')) return 'Okay, no download.';
        await _ctx?.read<DownloaderCubit>().downloadSong(now);
      case 'open':
        switch (a['screen']) {
          case 'lyrics':
            if (now == null) return nothing;
            _push(const FullscreenLyricsView());
          case 'equalizer':
            _push(const EqualizerView());
          case 'yourCorner':
            _push(const YourCornerView());
          case 'settings':
            _push(const SettingsView());
          case 'downloads':
            return 'Your downloads are in Library › Downloads.';
        }
      case 'video':
        if (now == null) return nothing;
        return Saathi.instance.playSong(
            now.title, now.artists.isEmpty ? '' : now.artists.first.name,
            video: true);
      case 'jam':
        final ctx = _ctx;
        if (ctx != null && ctx.mounted) await openJam(ctx);
    }
    return null;
  } catch (e) {
    log('Jarvix action $a failed: $e', name: 'Saathi');
    return "Couldn't do that one. 😅";
  }
}

/// The AI's "actions", kept to what this app knows (the server checks too).
List<JarvixAction> actionsOf(Object? v) => [
      for (final a in v is List ? v : const [])
        if (a is Map && a['do'] is String)
          {
            for (final e in a.entries)
              if (e.value is String || e.value is num || e.value is bool)
                '${e.key}': e.value as Object
          }
    ].take(4).toList();
