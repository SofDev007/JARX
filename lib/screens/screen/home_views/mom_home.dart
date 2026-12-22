// MOM edition Home (approved preview, 22 Dec 2026:
// jarx-releases/mockups/mom/home-preview.html): the greeting with
// "Radhe Radhe 🙏", the Pulse "Jump back in" card with its live line, and
// "Mummy's songs": her top 20 as big 16:9 YouTube pictures, two per row, with
// rank, length, name and artist. "See all my songs" opens every song she has
// played, most played first. Holding a card: "Don't show this here" (Home
// only). A new phone: "Songs for you, mummy" from Liked, then old classics
// from YouTube Music in the language she picked at first run.

import 'package:Bloomee/blocs/media_player/bloomee_player_cubit.dart';
import 'package:Bloomee/core/di/service_locator.dart';
import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/core/models/media_playlist_model.dart';
import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/screens/screen/home_views/home_rows.dart'
    show JumpBackInCard;
import 'package:Bloomee/screens/widgets/video_thumb.dart' show videoLength;
import 'package:Bloomee/services/db/dao/playlist_dao.dart';
import 'package:Bloomee/services/db/dao/track_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/services/db/mappers/media_item_mapper.dart';
import 'package:Bloomee/services/db/legacy/legacy_media_id_mapper.dart'
    show pluginYtMusicId;
import 'package:Bloomee/services/first_run.dart';
import 'package:Bloomee/services/recommendations/song_card.dart'
    show SongLanguage;
import 'package:Bloomee/services/mom_plays.dart';
import 'package:Bloomee/services/player/video_streams.dart' show ytVideoPlugin;
import 'package:Bloomee/src/rust/api/plugin/commands.dart';
import 'package:Bloomee/utils/load_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

const _surface = Color(0xFF1A111B);
const _text2 = Color(0xFFF2E7F0);
const _dim = Color(0xFF9C8F9E);
const _homeCount = 20;

/// Greeting by the hour: 5–12 morning, 12–17 afternoon, 17–21 evening,
/// 21–5 night.
String momGreeting(int hour) => hour >= 5 && hour < 12
    ? 'Good morning'
    : hour >= 12 && hour < 17
        ? 'Good afternoon'
        : hour >= 17 && hour < 21
            ? 'Good evening'
            : 'Good night';

/// The video id of a YouTube Music / YouTube song, else null.
String? youTubeIdOf(String trackId) {
  for (final p in [pluginYtMusicId, ytVideoPlugin]) {
    if (trackId.startsWith('$p::')) {
      final id = trackId.substring(p.length + 2);
      if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id)) return id;
    }
  }
  return null;
}

/// The card picture: YouTube's own 16:9 picture, else the album art.
String momThumb(Track t) {
  final yt = youTubeIdOf(t.id);
  if (yt != null) return 'https://i.ytimg.com/vi/$yt/hqdefault.jpg';
  return t.thumbnail.urlHigh ?? t.thumbnail.url;
}

void _play(BuildContext context, List<Track> list, int i, String title) =>
    context.read<BloomeePlayerCubit>().bloomeePlayer.loadPlaylist(
        Playlist(tracks: list, title: title),
        idx: i,
        doPlay: true);

class MomHome extends StatelessWidget {
  const MomHome({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Greeting(),
        const JumpBackInCard(),
        const SizedBox(height: 22),
        ValueListenableBuilder<int>(
          valueListenable: MomPlays.changed,
          builder: (context, _, __) => FutureBuilder<_HomeSongs>(
            future: _HomeSongs.load(),
            builder: (context, snap) {
              final h = snap.data;
              if (h == null) return const SizedBox(height: 200);
              return _MummysSongs(songs: h);
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: '${momGreeting(DateTime.now().hour)}, '),
          const TextSpan(
              text: 'Mummy',
              style: TextStyle(color: Default_Theme.accentColor2)),
          const TextSpan(text: '.\n'),
          const TextSpan(
              text: 'Radhe Radhe 🙏',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w500, color: _dim)),
        ]),
        style: Default_Theme.secondoryTextStyleMedium.merge(const TextStyle(
            fontSize: 25, fontWeight: FontWeight.w700, color: _text2)),
      ),
    );
  }
}

/// What Home shows: her songs (ranked) or, with no plays yet, songs for her.
class _HomeSongs {
  const _HomeSongs(this.all, this.shown, this.ranked);
  final List<Track> all, shown;
  final bool ranked;

  static Future<_HomeSongs> load() async {
    final all = await MomPlays.all();
    if (all.isNotEmpty) {
      final hidden = await MomPlays.hidden();
      return _HomeSongs(all,
          all.where((t) => !hidden.contains(t.id)).take(_homeCount).toList(),
          true);
    }
    return _HomeSongs(const [], await _forYou(), false);
  }

  /// A new phone: Liked songs, then old classics in her first-run language.
  static Future<List<Track>> _forYou() async {
    final out = <Track>[];
    try {
      final dao = PlaylistDAO(DBProvider.db, TrackDAO(DBProvider.db));
      final liked = await dao.getPlaylistByName(PlaylistDAO.likedPlaylist);
      if (liked != null) {
        out.addAll((await dao.getPlaylistTracks(liked.id)).map(trackDBToTrack));
      }
    } catch (_) {}
    if (out.length < _homeCount) {
      final langs = (await FirstRunPicks.load()).languages;
      final query = langs.isEmpty || langs.contains(SongLanguage.hindi)
          ? 'old hindi songs'
          : 'old ${langs.first.name} songs';
      out.addAll(await _search(query));
    }
    final seen = <String>{};
    return out.where((t) => seen.add(t.id)).take(_homeCount).toList();
  }

  static Future<List<Track>> _search(String query) async {
    try {
      final res = await ServiceLocator.pluginService.execute(
        pluginId: pluginYtMusicId,
        request: PluginRequest.contentResolver(ContentResolverCommand.search(
            query: query, filter: ContentSearchFilter.track)),
      );
      if (res case PluginResponse_Search(:final field0)) {
        return [
          for (final i in field0.items)
            if (i case MediaItem_Track(:final field0)) field0
        ];
      }
    } catch (_) {}
    return const [];
  }
}

class _MummysSongs extends StatelessWidget {
  const _MummysSongs({required this.songs});
  final _HomeSongs songs;

  @override
  Widget build(BuildContext context) {
    if (songs.shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Section(
            title: songs.ranked ? "Mummy's songs" : 'Songs for you, mummy',
            sub: songs.ranked
                ? 'The songs you play the most'
                : 'Your own favourites will come here as you listen',
          ),
          MomSongGrid(
              tracks: songs.shown,
              ranked: songs.ranked,
              hideable: songs.ranked,
              title: "Mummy's songs"),
          if (songs.ranked && songs.all.length > songs.shown.length)
            _SeeAll(count: songs.all.length),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.sub});
  final String title, sub;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: Default_Theme.secondoryTextStyleMedium.merge(
                    const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: _text2))),
            const SizedBox(height: 3),
            Text(sub,
                style: Default_Theme.secondoryTextStyle
                    .merge(const TextStyle(fontSize: 13, color: _dim))),
          ],
        ),
      );
}

class _SeeAll extends StatelessWidget {
  const _SeeAll({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Material(
          color: _surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFF3A2B3F))),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const MomAllSongsPage())),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('See all my songs',
                      style: Default_Theme.secondoryTextStyleMedium.merge(
                          const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: _text2))),
                  const SizedBox(width: 8),
                  Text('$count songs',
                      style: Default_Theme.secondoryTextStyle
                          .merge(const TextStyle(fontSize: 14, color: _dim))),
                  const Icon(Icons.chevron_right_rounded, color: _text2),
                ],
              ),
            ),
          ),
        ),
      );
}

/// "All my songs": everything she has played, most played first.
class MomAllSongsPage extends StatelessWidget {
  const MomAllSongsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Default_Theme.themeColor,
      appBar: AppBar(
        backgroundColor: Default_Theme.themeColor,
        surfaceTintColor: Default_Theme.themeColor,
        iconTheme: const IconThemeData(color: _text2),
        title: const Text('All my songs',
            style: TextStyle(
                color: _text2, fontSize: 22, fontWeight: FontWeight.w700)),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: MomPlays.changed,
        builder: (context, _, __) => FutureBuilder<List<Track>>(
          future: MomPlays.all(),
          builder: (context, snap) {
            final all = snap.data ?? const <Track>[];
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 160),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 16, left: 2),
                  child: Text('${all.length} songs, most played first',
                      style: const TextStyle(fontSize: 13, color: _dim)),
                ),
                MomSongGrid(tracks: all, ranked: true, title: 'All my songs'),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Big 16:9 cards, two per row. Tap plays the list from that song; holding
/// one (when [hideable]) offers "Don't show this here".
class MomSongGrid extends StatelessWidget {
  const MomSongGrid({
    super.key,
    required this.tracks,
    required this.title,
    this.ranked = false,
    this.hideable = false,
    this.onTap,
  });
  final List<Track> tracks;
  final String title;
  final bool ranked, hideable;

  /// Instead of playing the whole list (search results play one song).
  final void Function(Track)? onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      const gap = 12.0;
      final w = (c.maxWidth - gap) / 2;
      return Wrap(
        spacing: gap,
        runSpacing: 16,
        children: [
          for (var i = 0; i < tracks.length; i++)
            SizedBox(
              width: w,
              child: MomSongCard(
                track: tracks[i],
                rank: ranked ? i + 1 : null,
                onTap: () => onTap != null
                    ? onTap!(tracks[i])
                    : _play(context, tracks, i, title),
                onLongPress:
                    hideable ? () => _askHide(context, tracks[i]) : null,
              ),
            ),
        ],
      );
    });
  }
}

Future<void> _askHide(BuildContext context, Track t) async {
  final hide = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: const Color(0xFF1E1520),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: const Color(0xFF4A3A50),
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                    width: 96,
                    height: 54,
                    child: LoadImageCached(
                        imageUrl: momThumb(t),
                        fallbackUrl: t.thumbnail.url,
                        fit: BoxFit.cover)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: _text2)),
                    Text(_artists(t),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, color: _dim)),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 18),
            _SheetButton("Don't show this here", Default_Theme.accentColor2,
                Colors.white, () => Navigator.pop(c, true)),
            const SizedBox(height: 10),
            _SheetButton('Keep it', const Color(0xFF2F2333), _text2,
                () => Navigator.pop(c, false)),
          ],
        ),
      ),
    ),
  );
  if (hide == true) {
    await MomPlays.hide(t.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Hidden from Home. It stays in All my songs.')));
    }
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton(this.label, this.bg, this.fg, this.onTap);
  final String label;
  final Color bg, fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            padding: const EdgeInsets.all(16),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: onTap,
          child: Text(label,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
      );
}

String _artists(Track t) => t.artists.map((a) => a.name).join(', ');

/// One song: its picture (rank, length, and an equalizer while it plays),
/// then its name and artist.
class MomSongCard extends StatelessWidget {
  const MomSongCard(
      {super.key,
      required this.track,
      required this.onTap,
      this.rank,
      this.onLongPress});
  final Track track;
  final int? rank;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final player = context.read<BloomeePlayerCubit>().bloomeePlayer;
    final ms = track.durationMs?.toInt() ?? 0;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StreamBuilder(
            stream: player.mediaItem,
            builder: (context, _) {
              final now = player.currentMedia.id == track.id;
              return AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  decoration: BoxDecoration(
                    color: _surface,
                    borderRadius: BorderRadius.circular(14),
                    border: now
                        ? Border.all(color: Default_Theme.accentColor2, width: 2)
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(now ? 12 : 14),
                    child: Stack(fit: StackFit.expand, children: [
                      LoadImageCached(
                          imageUrl: momThumb(track),
                          fallbackUrl: track.thumbnail.url,
                          fit: BoxFit.cover),
                      if (rank != null)
                        Positioned(
                          left: 6,
                          top: 6,
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 24),
                            height: 24,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: Default_Theme.accentColor2,
                                borderRadius: BorderRadius.circular(12)),
                            child: Text('$rank',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ),
                      if (ms > 0)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(5)),
                            child: Text(videoLength(Duration(milliseconds: ms)),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ),
                      if (now)
                        Container(
                          color: Colors.black.withValues(alpha: 0.6),
                          child: const Icon(Icons.graphic_eq_rounded,
                              color: Default_Theme.accentColor2, size: 34),
                        ),
                    ]),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 7),
          Text(track.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Default_Theme.secondoryTextStyleMedium.merge(
                  const TextStyle(
                      fontSize: 15.5,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: _text2))),
          const SizedBox(height: 2),
          Text(_artists(track),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Default_Theme.secondoryTextStyle
                  .merge(const TextStyle(fontSize: 13, color: _dim))),
        ],
      ),
    );
  }
}
