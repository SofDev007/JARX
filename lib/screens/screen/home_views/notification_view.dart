import 'package:Bloomee/blocs/notification/notification_cubit.dart';
import 'package:Bloomee/services/inbox/boss_inbox.dart';
import 'package:Bloomee/screens/widgets/sign_board_widget.dart';
import 'package:flutter/material.dart';
import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:Bloomee/l10n/app_localizations.dart';
import 'package:icons_plus/icons_plus.dart';

import 'notification_views/notification_tile.dart';

class NotificationView extends StatefulWidget {
  const NotificationView({super.key});

  @override
  State<NotificationView> createState() => _NotificationViewState();
}

class _NotificationViewState extends State<NotificationView> {
  @override
  void initState() {
    super.initState();
    BossInbox.markSeen(); // the bell was opened: the glow stops
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PopScope(
      onPopInvoked: (didPop) {
        if (didPop) {
          context.read<NotificationCubit>().clearNotification();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          actions: [
            IconButton(
              onPressed: () {
                context.read<NotificationCubit>().clearNotification(all: true);
              },
              icon: const Icon(
                MingCute.broom_fill,
                color: Default_Theme.primaryColor1,
              ),
            ),
          ],
          title: Text(
            l10n.notificationsTitle,
            style: const TextStyle(
                    color: Default_Theme.primaryColor1,
                    fontSize: 20,
                    fontWeight: FontWeight.bold)
                .merge(Default_Theme.secondoryTextStyle),
          ),
        ),
        body: BlocBuilder<NotificationCubit, NotificationState>(
          builder: (context, state) {
            if (state is NotificationInitial || state.notifications.isEmpty) {
              return Center(
                child: SignBoardWidget(
                    message: l10n.notificationsEmpty,
                    icon: MingCute.notification_off_line),
              );
            }
            return ListView.builder(
              itemCount: state.notifications.length,
              itemBuilder: (context, index) {
                return NotificationTile(
                  notification: state.notifications[index],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
