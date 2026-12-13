import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/screens/widgets/christmas/home_card.dart';
import 'package:Bloomee/screens/widgets/christmas/shake_tip.dart';
import 'package:flutter/material.dart';

class ReplayShakeTipButton extends StatelessWidget {
  const ReplayShakeTipButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _ShakeTipPreview()),
        ),
        child: const Text('Replay Shake Tip',
            style: TextStyle(color: Default_Theme.accentColor2)),
      );
}

/// Keep preview taps separate from the real shake sensor and completion flag.
class _ShakeTipPreview extends StatefulWidget {
  const _ShakeTipPreview();

  @override
  State<_ShakeTipPreview> createState() => _ShakeTipPreviewState();
}

class _ShakeTipPreviewState extends State<_ShakeTipPreview> {
  final _link = LayerLink();
  final _stage = ValueNotifier(1);

  @override
  void dispose() {
    _stage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Shake tip preview')),
        body: Stack(children: [
          ListView(children: [
            IgnorePointer(child: shakeTipPreviewCard(_link)),
            const SizedBox(height: 160),
            Wrap(alignment: WrapAlignment.center, spacing: 12, children: [
              TextButton(
                onPressed: () {
                  _stage.value = 0;
                  _stage.value = 1;
                },
                child: const Text('Replay'),
              ),
              TextButton(
                onPressed: () => _stage.value = 2,
                child: const Text('Simulate one shake'),
              ),
            ]),
            SizedBox(height: MediaQuery.sizeOf(context).height * .7),
          ]),
          ShakeTipLayer(link: _link, previewStage: _stage),
        ]),
      );
}
