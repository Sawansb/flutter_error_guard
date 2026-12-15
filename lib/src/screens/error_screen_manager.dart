import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../core/error_guard_config.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';

/// Default error categories that trigger full-screen error presentation when
/// `ErrorGuardConfig.showErrorScreen` is enabled.
const Set<AppErrorType> defaultFullScreenErrorTypes = {
  AppErrorType.nullCheck,
  AppErrorType.asynchronous,
  AppErrorType.isolate,
  AppErrorType.server,
  AppErrorType.authentication,
  AppErrorType.unknown,
};

/// Manages the root-level full-screen error presentation state.
class ErrorScreenManager extends ChangeNotifier {
  AppErrorDetails? _currentError;
  bool _pendingNotification = false;
  bool _customScreenFailed = false;
  int _screenBuildDepth = 0;

  /// Currently presented full-screen error, or `null` when hidden.
  AppErrorDetails? get currentError => _currentError;

  /// Whether a full-screen error interface is currently active.
  bool get isVisible => _currentError != null;

  /// Whether the custom `errorBuilder` failed for the active error, causing
  /// fallback to the built-in [DefaultErrorScreen].
  bool get customScreenFailed => _customScreenFailed;

  /// Whether an error screen widget subtree is currently in its build phase.
  bool get isBuildingScreen => _screenBuildDepth > 0;

  /// Marks entry into building a custom full-screen error widget.
  void beginScreenBuild() {
    _screenBuildDepth += 1;
  }

  /// Marks exit from building a custom full-screen error widget.
  void endScreenBuild() {
    if (_screenBuildDepth > 0) {
      _screenBuildDepth -= 1;
    }
  }

  /// Evaluates whether [error] should be presented full-screen under [config].
  bool shouldPresentFullScreen(AppErrorDetails error, ErrorGuardConfig config) {
    if (!config.showErrorScreen) {
      return false;
    }

    final predicate = config.shouldShowFullScreen;
    if (predicate != null) {
      try {
        return predicate(error);
      } catch (_) {
        return false;
      }
    }

    return config.fullScreenErrorTypes.contains(error.type);
  }

  /// Presents the full-screen error interface for [error].
  void show(AppErrorDetails error) {
    _currentError = error;
    _customScreenFailed = false;
    _notifySafely();
  }

  /// Marks that the custom `errorBuilder` failed while building [currentError],
  /// switching presentation to the safe built-in fallback without looping.
  void markCustomScreenFailed() {
    if (_customScreenFailed) {
      return;
    }
    _customScreenFailed = true;
    _notifySafely();
  }

  /// Dismisses the active full-screen error interface, if any.
  void dismiss() {
    if (_currentError == null && !_customScreenFailed) {
      return;
    }
    _currentError = null;
    _customScreenFailed = false;
    _notifySafely();
  }

  /// Resets state cleanly (used during disposal/test teardown).
  void reset() {
    _currentError = null;
    _customScreenFailed = false;
    _pendingNotification = false;
    _screenBuildDepth = 0;
    notifyListeners();
  }

  void _notifySafely() {
    SchedulerBinding? binding;
    try {
      binding = SchedulerBinding.instance;
    } catch (_) {
      notifyListeners();
      return;
    }

    final phase = binding.schedulerPhase;
    if (phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks) {
      notifyListeners();
      return;
    }

    if (_pendingNotification) {
      return;
    }
    _pendingNotification = true;
    binding.addPostFrameCallback((_) {
      _pendingNotification = false;
      notifyListeners();
    });
    binding.ensureVisualUpdate();
  }
}
