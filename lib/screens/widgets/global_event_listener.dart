import 'package:Bloomee/core/edition.dart';
import 'package:Bloomee/core/models/app_notification.dart';
import 'package:Bloomee/screens/screen/home_views/notification_views/notification_tile.dart';
import 'dart:async';
import 'dart:developer';
import 'package:Bloomee/blocs/global_events/global_events_cubit.dart';
import 'package:Bloomee/core/events/global_event_bus.dart';
import 'package:Bloomee/l10n/app_localizations.dart';
import 'package:Bloomee/screens/screen/common_views/changelog_reader.dart';
import 'package:Bloomee/screens/widgets/bloomee_ui_kit/bloomee_dialog.dart';
import 'package:Bloomee/screens/widgets/snackbar.dart';
import 'package:Bloomee/screens/widgets/update_tour.dart';
import 'package:Bloomee/screens/screen/home_views/notification_view.dart';
import 'package:Bloomee/services/app_updater.dart';
import 'package:Bloomee/services/plugin/plugin_event_bus.dart';
import 'package:Bloomee/src/rust/api/plugin/events.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:Bloomee/utils/friendly_error.dart';

Future<void> openURL(String url) async {
  launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

class GlobalEventListener extends StatefulWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  const GlobalEventListener(
      {super.key, required this.child, required this.navigatorKey});

  @override
  State<GlobalEventListener> createState() => _GlobalEventListenerState();
}

class _GlobalEventListenerState extends State<GlobalEventListener> {
  StreamSubscription<PluginManagerEvent>? _pluginSub;
  StreamSubscription<AppError>? _appErrorSub;

  /// Rate-limit snackbars: track last message + timestamp to avoid flooding.
  String? _lastSnackbarMessage;
  DateTime _lastSnackbarTime = DateTime(2000);
  static const _snackbarCooldown = Duration(seconds: 2);

  /// Show a snackbar only if it's not a duplicate within the cooldown window.
  void _throttledSnackbar(String message) {
    final now = DateTime.now();
    if (message == _lastSnackbarMessage &&
        now.difference(_lastSnackbarTime) < _snackbarCooldown) {
      return; // suppress duplicate within cooldown
    }
    _lastSnackbarMessage = message;
    _lastSnackbarTime = now;
    SnackbarService.showMessage(message);
  }

  @override
  void initState() {
    super.initState();
    _pluginSub = PluginEventBus.instance.events.listen(_onPluginEvent);
    _appErrorSub = GlobalEventBus.instance.errors.listen(_onAppError);
    // MOM edition: no guided tour; a compulsory update opens the bell page
    // (Download / Install) straight away.
    if (kMomEdition) UpdateGate.showingTour.addListener(_momOpenBell);
    UpdateGate.onPlayBlocked = () => SnackbarService.showMessage(
          kMomEdition
              ? 'Mummy, JARX needs a quick update first.'
              : 'Unable to play music. Update JARX from the bell icon.',
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'Click here', onPressed: _openBell),
        );
  }

  /// The bell page, where the update waits (once, not stacked).
  bool _bellOpen = false;
  void _openBell() {
    if (_bellOpen) return;
    final nav = widget.navigatorKey.currentState;
    if (nav == null) return UpdateGate.showTour();
    UpdateGate.showingTour.value = false;
    _bellOpen = true;
    nav
        .push(MaterialPageRoute(builder: (_) => const NotificationView()))
        .whenComplete(() => _bellOpen = false);
  }

  void _momOpenBell() {
    if (!UpdateGate.showingTour.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _openBell());
  }

  @override
  void dispose() {
    if (kMomEdition) UpdateGate.showingTour.removeListener(_momOpenBell);
    _pluginSub?.cancel();
    _appErrorSub?.cancel();
    super.dispose();
  }

  void _onAppError(AppError error) {
    log('App error: $error', name: 'GlobalEventListener');
    switch (error) {
      case PluginNotLoadedError(:final pluginId):
        _throttledSnackbar('Plugin "$pluginId" is not loaded.');
      case MalformedMediaIdError():
        _throttledSnackbar("This song's link is damaged and can't be opened.");
      case PluginErrorEvent(:final message):
        _throttledSnackbar(message);
      case NetworkFailureError(:final message):
        _throttledSnackbar(message);
    }
  }

  void _onPluginEvent(PluginManagerEvent event) {
    switch (event) {
      case PluginManagerEvent_PluginLoadFailed(:final id, :final error):
        log('Plugin load failed: $id — $error', name: 'GlobalEventListener');
        // Raw reasons stay in the log; the snackbar gets plain words.
        _throttledSnackbar('Plugin "$id" failed to load. '
            '${friendlyError(error, fallback: 'Try again later.')}');
      case PluginManagerEvent_PluginUnloadFailed(:final id, :final error):
        log('Plugin unload failed: $id — $error', name: 'GlobalEventListener');
        _throttledSnackbar('Plugin "$id" failed to unload. '
            '${friendlyError(error, fallback: 'Try again.')}');
      case PluginManagerEvent_PluginInstallFailed(:final id, :final error):
        log('Plugin install failed: $id — $error', name: 'GlobalEventListener');
        _throttledSnackbar('Plugin "$id" could not be installed. '
            '${friendlyError(error, fallback: 'The file may be damaged or not made for this version of JARX.')}');
      case PluginManagerEvent_PluginDeleteFailed(:final id, :final error):
        log('Plugin delete failed: $id — $error', name: 'GlobalEventListener');
        _throttledSnackbar('Plugin "$id" could not be deleted. '
            '${friendlyError(error, fallback: 'Try again.')}');
      case PluginManagerEvent_Error(:final message):
        log('Plugin system error: $message', name: 'GlobalEventListener');
        _throttledSnackbar(friendlyError(message,
            fallback: 'Something went wrong with a plugin. Try again.'));
      case PluginManagerEvent_PluginInstalled(:final id):
        // MOM edition: plugin updates are silent.
        if (mounted && !kMomEdition) {
          _throttledSnackbar(
              AppLocalizations.of(context)!.pluginSnackbarInstalled(id));
        }
      case PluginManagerEvent_PluginLoaded(:final id):
        log('Plugin loaded: $id', name: 'GlobalEventListener');
      case PluginManagerEvent_PluginDeleted(:final id):
        if (mounted && !kMomEdition) {
          _throttledSnackbar(
              AppLocalizations.of(context)!.pluginSnackbarDeleted(id));
        }
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<GlobalEventsCubit, GlobalEventsState>(
      listener: (context, state) {
        final dialogContext = widget.navigatorKey.currentContext ?? context;
        switch (state.runtimeType) {
          case UpdateAvailable:
            final s = state as UpdateAvailable;
            final l10n = AppLocalizations.of(dialogContext)!;
            log("Update Available: ${s.newVersion}+${s.newBuild}");
            showBloomeeDialog(
              context: dialogContext,
              title: l10n.dialogUpdateAvailable,
              // "Current build", then "Latest build" with its date and
              // notes (built by notesSince).
              subtitle: s.notes.isEmpty
                  ? l10n.updateAvailableBody(s.newVersion, s.newBuild)
                  : s.notes.length > 700
                      ? '${s.notes.substring(0, 700)}…\n(Full list in the Home bell.)'
                      : s.notes,
              icon: Icons.system_update_rounded,
              actions: [
                BloomeeDialogAction.text(l10n.buttonLater),
                BloomeeDialogAction.filled(l10n.dialogUpdateNow, onPressed: () {
                  // The in-app updater, with the full notes.
                  Navigator.of(dialogContext).push(MaterialPageRoute(
                      builder: (_) => UpdateNotesView(
                          notification: AppNotification(
                              title: 'JARX ${s.newVersion} (build ${s.newBuild}) is available',
                              body: s.notes,
                              type: 'app_update',
                              url: s.downloadUrl))));
                }),
              ],
            );
            break;
          case AlertDialogState:
            final s = state as AlertDialogState;
            final l10n = AppLocalizations.of(dialogContext)!;
            showBloomeeDialog(
              context: dialogContext,
              title: s.title,
              subtitle: s.content,
              actions: [
                BloomeeDialogAction.filled(l10n.buttonOk),
              ],
            );
            break;
          case WhatIsNewState:
            final s = state as WhatIsNewState;
            Navigator.of(dialogContext).push(
              PageRouteBuilder(
                pageBuilder: (context, animation, secondaryAnimation) =>
                    ChangelogScreen(
                  changelogText: s.changeLogs,
                  showOlderVersions: false,
                ),
                transitionsBuilder:
                    (context, animation, secondaryAnimation, child) {
                  final tween = Tween<Offset>(
                          begin: const Offset(0.0, 1.0), end: Offset.zero)
                      .chain(CurveTween(curve: Curves.easeOut));
                  return SlideTransition(
                    position: animation.drive(tween),
                    child: child,
                  );
                },
                transitionDuration: const Duration(milliseconds: 300),
              ),
            );
            break;
          default:
            break;
        }
      },
      child: Stack(fit: StackFit.expand, children: [
        widget.child,
        // Compulsory update: the guided tour, above every screen.
        ValueListenableBuilder<bool>(
          valueListenable: UpdateGate.showingTour,
          builder: (_, on, __) => on && !kMomEdition
              ? UpdateTour(navigatorKey: widget.navigatorKey)
              : const SizedBox.shrink(),
        ),
      ]),
    );
  }
}
