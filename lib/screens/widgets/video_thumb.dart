// YouTube (ytvideo) tracks in lists: the video's own 16:9 picture with its
// length on it, and a small "Music" / "Video" tag (MediaKinds). Other
// sources keep their square cover.

import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/services/media_kind.dart';
import 'package:Bloomee/services/player/video_streams.dart' show ytVideoPlugin;
import 'package:Bloomee/utils/load_image.dart';
import 'package:flutter/material.dart';

bool isYouTubeVideo(String trackId) => trackId.startsWith('$ytVideoPlugin::');

/// "4:28", "1:02:15".
String videoLength(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

class VideoThumb extends StatelessWidget {
  const VideoThumb(this.track, {super.key, this.height = 50});
  final Track track;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ms = track.durationMs?.toInt() ?? 0;
    final url = track.thumbnail.urlLow ?? track.thumbnail.url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: height * 16 / 9,
        height: height,
        child: Stack(fit: StackFit.expand, children: [
          LoadImageCached(imageUrl: url, fallbackUrl: url, fit: BoxFit.cover),
          if (ms > 0)
            Positioned(
              right: 3,
              bottom: 3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(4)),
                child: Text(videoLength(Duration(milliseconds: ms)),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700)),
              ),
            ),
        ]),
      ),
    );
  }
}

/// "Music" (pink) or "Video" (blue).
class KindTag extends StatelessWidget {
  const KindTag(this.track, {super.key});
  final Track track;

  @override
  Widget build(BuildContext context) {
    final song = MediaKinds.of(track) == MediaKind.song;
    final color =
        song ? Default_Theme.accentColor2 : Default_Theme.accentColor1light;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.17),
          borderRadius: BorderRadius.circular(5)),
      child: Text(song ? 'Music' : 'Video',
          style: TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.w700)),
    );
  }
}
