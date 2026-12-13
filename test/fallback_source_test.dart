// A broken YouTube song falls back to JioSaavn first; YouTube copies only
// when nothing else has it.
//
// Run with: flutter test test/fallback_source_test.dart

import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/services/db/legacy/legacy_media_id_mapper.dart';
import 'package:Bloomee/services/meta_resolver/smart_track_replacement_service.dart';
import 'package:Bloomee/services/player/fallback_source.dart';
import 'package:flutter_test/flutter_test.dart';

const _saavn = 'content-resolver.bloomfactory.jiosaavn';

Track _t(String id, String artist) => Track(
      id: id,
      title: 'Kesariya',
      artists: [ArtistSummary(id: artist, name: artist)],
      thumbnail: const Artwork(url: '', layout: ImageLayout.square),
      isExplicit: false,
    );

class _Service extends Fake implements SmartTrackReplacementService {
  _Service(this.all);
  final List<SmartTrackReplacementCandidate> all;
  final asked = <List<String>>[];

  @override
  Future<List<SmartTrackReplacementCandidate>> searchCandidates(
    Track originalTrack, {
    int limit = 8,
    bool Function(String pluginId)? onlyPlugins,
  }) async {
    final got = [
      for (final c in all)
        if (onlyPlugins == null || onlyPlugins(c.pluginId)) c,
    ];
    asked.add([for (final c in got) c.pluginId]);
    return got;
  }
}

SmartTrackReplacementCandidate _c(String plugin, String id, double conf) =>
    SmartTrackReplacementCandidate(
      track: _t('$plugin::$id', 'Arijit Singh'),
      pluginId: plugin,
      pluginName: plugin,
      confidence: conf,
    );

void main() {
  final broken = _t('$pluginYtMusicId::vid1', 'Arijit Singh');

  test('JioSaavn wins even when YouTube copies score higher', () async {
    final s = _Service([
      _c(pluginYtVideoId, 'vid2', 0.99),
      _c(pluginYtMusicId, 'vid3', 0.98),
      _c(_saavn, 'abc', 0.6),
    ]);
    final pick = await pickFallback(s, broken);
    expect(pick!.track.id, '$_saavn::abc');
    expect(s.asked, [
      [_saavn]
    ]); // YouTube never searched
  });

  test('YouTube only when JioSaavn has nothing, never the same video',
      () async {
    final s = _Service([
      _c(pluginYtVideoId, 'vid1', 0.99), // same video: breaks the same way
      _c(pluginYtVideoId, 'vid2', 0.9),
      _c(_saavn, 'weak', 0.2), // below the bar
    ]);
    final pick = await pickFallback(s, broken);
    expect(pick!.track.id, '$pluginYtVideoId::vid2');
    expect(s.asked, hasLength(2));
  });

  test('nothing anywhere: null', () async {
    expect(await pickFallback(_Service([]), broken), isNull);
  });
}
