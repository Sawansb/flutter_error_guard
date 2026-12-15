import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/error_guard.dart';
import '../core/error_guard_config.dart';
import '../models/app_error_details.dart';
import '../recovery/error_recovery.dart';
import 'default_error_screen.dart';
import 'error_screen_manager.dart';

/// Root host widget that keeps [child] mounted while displaying a full-screen
/// error overlay whenever [FlutterErrorGuard] activates screen presentation.
///
/// Used automatically when calling `FlutterErrorGuard.initialize(child: ...)`,
/// or explicitly via `FlutterErrorGuard.wrap(child: ...)` (for example inside
/// `MaterialApp.builder`).
class ErrorGuardScope extends StatelessWidget {
  /// The application or subtree wrapped by the error guard host.
  final Widget child;

  /// Creates an [ErrorGuardScope].
  const ErrorGuardScope({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ErrorOverlay(
      screenManager: FlutterErrorGuard.screenManager,
      recovery: FlutterErrorGuard.recoveryManager,
      configProvider: () => FlutterErrorGuard.config,
      child: child,
    );
  }
}

/// Overlay widget that listens to [ErrorScreenManager] and renders either the
/// custom `errorBuilder` or [DefaultErrorScreen] above [child].
class ErrorOverlay extends StatefulWidget {
  /// Subtree to keep alive underneath the overlay.
  final Widget child;

  /// Screen state manager controlling overlay visibility.
  final ErrorScreenManager screenManager;

  /// Recovery controller handling retry/home/support actions.
  final ErrorRecovery recovery;

  /// Supplies the active [ErrorGuardConfig].
  final ErrorGuardConfig Function() configProvider;

  /// Creates an [ErrorOverlay].
  const ErrorOverlay({
    super.key,
    required this.child,
    required this.screenManager,
    required this.recovery,
    required this.configProvider,
  });

  @override
  State<ErrorOverlay> createState() => _ErrorOverlayState();
}

class _ErrorOverlayState extends State<ErrorOverlay> {
  bool _insideCustomScreenBuild = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.screenManager,
      builder: (context, child) {
        final activeError = widget.screenManager.currentError;
        if (activeError == null) {
          return child!;
        }

        final overlayContent = _wrapWithAmbientProviders(
          context,
          _buildErrorScreen(context, activeError),
        );

        final direction = Directionality.maybeOf(context) ?? TextDirection.ltr;

        return Stack(
          textDirection: direction,
          fit: StackFit.expand,
          children: [
            child!,
            Positioned.fill(child: overlayContent),
          ],
        );
      },
      child: widget.child,
    );
  }

  Widget _buildErrorScreen(BuildContext context, AppErrorDetails error) {
    final config = widget.configProvider();
    final customBuilder = config.errorBuilder;

    if (customBuilder != null &&
        !widget.screenManager.customScreenFailed &&
        !_insideCustomScreenBuild) {
      try {
        final built = customBuilder(context, error, error.stackTrace);
        return _ScreenFallbackGuardWidget(
          onEnterBuild: () {
            _insideCustomScreenBuild = true;
            widget.screenManager.beginScreenBuild();
          },
          onExitBuild: () {
            widget.screenManager.endScreenBuild();
            _insideCustomScreenBuild = false;
          },
          onChildBuildError: () {
            widget.screenManager.markCustomScreenFailed();
          },
          child: built,
        );
      } catch (_) {
        widget.screenManager.markCustomScreenFailed();
      }
    }

    try {
      return DefaultErrorScreen(
        error: error,
        stackTrace: error.stackTrace,
        actions: config.actions,
        recovery: widget.recovery,
        onDismiss: widget.screenManager.dismiss,
        showDetails: kDebugMode || config.showStackTrace,
      );
    } catch (_) {
      return const _EmergencyMinimalScreen();
    }
  }

  Widget _wrapWithAmbientProviders(BuildContext context, Widget child) {
    var result = child;

    if (context.findAncestorWidgetOfExactType<Theme>() == null) {
      final brightness =
          MediaQuery.maybePlatformBrightnessOf(context) ??
          PlatformDispatcher.instance.platformBrightness;
      final fallbackTheme = brightness == Brightness.dark
          ? ThemeData.dark(useMaterial3: true)
          : ThemeData.light(useMaterial3: true);
      result = Theme(data: fallbackTheme, child: result);
    }

    if (MediaQuery.maybeOf(context) == null) {
      final view = View.maybeOf(context);
      final data = view != null
          ? MediaQueryData.fromView(view)
          : const MediaQueryData();
      result = MediaQuery(data: data, child: result);
    }

    if (Directionality.maybeOf(context) == null) {
      result = Directionality(textDirection: TextDirection.ltr, child: result);
    }

    return result;
  }
}

class _ScreenFallbackGuardWidget extends StatelessWidget {
  final Widget child;
  final VoidCallback onEnterBuild;
  final VoidCallback onExitBuild;
  final VoidCallback onChildBuildError;

  const _ScreenFallbackGuardWidget({
    required this.child,
    required this.onEnterBuild,
    required this.onExitBuild,
    required this.onChildBuildError,
  });

  @override
  StatelessElement createElement() => _ScreenFallbackGuardElement(this);

  @override
  Widget build(BuildContext context) => child;
}

class _ScreenFallbackGuardElement extends StatelessElement {
  _ScreenFallbackGuardElement(_ScreenFallbackGuardWidget super.widget);

  @override
  void performRebuild() {
    final guard = widget as _ScreenFallbackGuardWidget;
    guard.onEnterBuild();
    final previousCount = FlutterErrorGuard.handledErrorCount;
    try {
      super.performRebuild();
    } finally {
      guard.onExitBuild();
      if (FlutterErrorGuard.handledErrorCount > previousCount) {
        guard.onChildBuildError();
      }
    }
  }
}

class _EmergencyMinimalScreen extends StatelessWidget {
  const _EmergencyMinimalScreen();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFFFFFFFF),
      child: Center(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            'Something went wrong',
            style: TextStyle(
              color: Color(0xFF1F1F1F),
              fontSize: 18,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}
