// Song or video? YouTube (the ytvideo plugin) has comedy, vlogs and podcasts
// next to music videos; Your corner counts songs and videos apart, and
// suggestions keep them apart (a video suggests videos, a song suggests
// songs).
//
// YouTube's own category ("Music", "Comedy", …) decides when known: plugin v7
// gives it for "<id>#category", asked once per video when it plays and kept
// here. Until then (or with an older plugin) length, title and channel
// decide.

import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:Bloomee/core/di/service_locator.dart';
import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/plugins/utils/media_id.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/services/player/video_streams.dart' show ytVideoPlugin;
import 'package:Bloomee/src/rust/api/plugin/commands.dart';

enum MediaKind { song, video }

class MediaKinds {
  MediaKinds._();

  static const _key = 'ytCategories1';
  static const _keep = 3000;

  /// Video id -> YouTube's category, oldest first (map literals keep order).
  static final _category = <String, String>{};
  static final _asked = <String>{};
  static bool _loaded = false;

  /// Song or video, at once (what's known now).
  static MediaKind of(Track t) => kindOf(
      id: t.id,
      title: t.title,
      channel: t.artists.isEmpty ? '' : t.artists.first.name,
      seconds: (t.durationMs?.toInt() ?? 0) ~/ 1000);

  static MediaKind kindOf(
      {required String id,
      required String title,
      required String channel,
      required int seconds,
      String? category}) {
    final parts = tryParseMediaId(id);
    if (parts?.pluginId != ytVideoPlugin) {
      // YouTube Music, JioSaavn, files: songs, unless far too long for one
      // (podcasts, hour-long mixes).
      return seconds > 20 * 60 ? MediaKind.video : MediaKind.song;
    }
    final cat = category ?? _category[parts!.localId];
    if (seconds > 20 * 60) return MediaKind.video;
    if (cat != null) return cat == 'Music' ? MediaKind.song : MediaKind.video;
    if (seconds > 15 * 60) return MediaKind.video;
    return looksLikeMusic(title, channel) ? MediaKind.song : MediaKind.video;
  }

  static final _musicTitle = RegExp(
      r'official (music )?(video|audio|song)|lyric|full (song|video|audio)|'
      r'(audio|video) song|music video|\bsong\b|\bmv\b|remix|unplugged|'
      r'\bcover\b|acoustic|jukebox|title track|\bft\.? .*\|.*(music|records)',
      caseSensitive: false);
  static final _musicChannel = RegExp(
      r't-series|sony music|zee music|saregama|tips (official|music)|\byrf\b|'
      r'speed records|desi music|white hill|eros now music|times music|vevo|'
      r'- topic$|\bmusic\b|\brecords\b|\bbeats\b',
      caseSensitive: false);

  /// Title or channel says it's music.
  static bool looksLikeMusic(String title, String channel) =>
      _musicTitle.hasMatch(title) || _musicChannel.hasMatch(channel);

  /// Reads the categories kept on this phone (once).
  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await SettingsDAO(DBProvider.db).getSettingStr(_key);
      if (raw == null || raw.isEmpty) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      m.forEach((k, v) => _category.putIfAbsent(k, () => v.toString()));
    } catch (e) {
      log('Reading categories failed: $e', name: 'MediaKinds');
    }
  }

  /// A YouTube video started: ask its category once (plugin v7), so it's
  /// right from now on.
  static Future<void> learn(Track t) async {
    final parts = tryParseMediaId(t.id);
    if (parts == null || parts.pluginId != ytVideoPlugin) return;
    final id = parts.localId;
    if (_category.containsKey(id) || !_asked.add(id)) return;
    try {
      await load();
      final r = await ServiceLocator.pluginService.execute(
        pluginId: ytVideoPlugin,
        request: PluginRequest.contentResolver(
            ContentResolverCommand.getTrackDetails(id: '$id#category')),
      );
      if (r is! PluginResponse_TrackDetails) return;
      final album = r.field0.album;
      if (album == null || album.id != 'yt-category') return;
      _category[id] = album.title;
      while (_category.length > _keep) {
        _category.remove(_category.keys.first);
      }
      await SettingsDAO(DBProvider.db)
          .putSettingStr(_key, jsonEncode(_category));
    } catch (e) {
      // Older plugin (no categories) or offline: length and title decide.
      log('No category for $id: $e', name: 'MediaKinds');
    }
  }
}
