import 'package:flutter/widgets.dart';

import '../core/error_manager.dart';
import '../models/app_error_details.dart';
import '../models/app_error_type.dart';
import '../models/error_source.dart';
import 'error_guard_actions.dart';

/// Outcome of attempting an explicit recovery action.
enum RecoveryAttemptStatus {
  /// The configured recovery callback completed without throwing.
  succeeded,

  /// A recovery attempt is already in progress.
  inProgress,

  /// No recovery callback was configured.
  notConfigured,

  /// Retry was blocked by cooldown or maximum retry attempt limit.
  rateLimited,

  /// The recovery callback itself threw an exception.
  failed,
}

/// Coordinates explicit recovery actions while guarding against recovery loops.
class ErrorRecovery extends ChangeNotifier {
  final ErrorManager _manager;
  final VoidCallback _onDismissRequested;
  final DateTime Function() _now;

  bool _isRecovering = false;
  int _retryAttempts = 0;
  DateTime? _lastAttemptAt;
  String? _activeErrorId;
  RecoveryAttemptStatus? _lastStatus;

  /// Creates an [ErrorRecovery] controller.
  ErrorRecovery({
    required ErrorManager manager,
    required VoidCallback onDismissRequested,
    DateTime Function()? clock,
  }) : _manager = manager,
       _onDismissRequested = onDismissRequested,
       _now = clock ?? (() => DateTime.now().toUtc());

  /// Whether an asynchronous recovery callback is currently running.
  bool get isRecovering => _isRecovering;

  /// Number of retry attempts made for the current error occurrence.
  int get retryAttempts => _retryAttempts;

  /// Most recent recovery attempt status for the current error.
  RecoveryAttemptStatus? get lastStatus => _lastStatus;

  /// Whether another retry attempt is permitted for [actions].
  bool canRetry(ErrorGuardActions actions) {
    if (!actions.hasRetryAction) {
      return false;
    }
    return _retryAttempts < actions.maxRetryAttempts;
  }

  /// Resets retry counters when a new error screen is presented or dismissed.
  void resetForError(String? errorId) {
    if (_activeErrorId == errorId && errorId != null) {
      return;
    }
    _activeErrorId = errorId;
    _isRecovering = false;
    _retryAttempts = 0;
    _lastAttemptAt = null;
    _lastStatus = null;
  }

  /// Executes the developer-configured retry / state-reset callbacks.
  Future<RecoveryAttemptStatus> retry(
    AppErrorDetails error,
    ErrorGuardActions actions,
  ) async {
    if (!actions.hasRetryAction) {
      _lastStatus = RecoveryAttemptStatus.notConfigured;
      notifyListeners();
      return RecoveryAttemptStatus.notConfigured;
    }

    if (_isRecovering) {
      return RecoveryAttemptStatus.inProgress;
    }

    if (_retryAttempts >= actions.maxRetryAttempts) {
      _lastStatus = RecoveryAttemptStatus.rateLimited;
      notifyListeners();
      return RecoveryAttemptStatus.rateLimited;
    }

    final now = _now();
    final last = _lastAttemptAt;
    if (last != null && now.difference(last) < actions.retryCooldown) {
      _lastStatus = RecoveryAttemptStatus.rateLimited;
      notifyListeners();
      return RecoveryAttemptStatus.rateLimited;
    }

    _activeErrorId ??= error.id;
    _isRecovering = true;
    _retryAttempts += 1;
    _lastAttemptAt = now;
    notifyListeners();

    try {
      if (actions.onResetState != null) {
        await actions.onResetState!(error);
      }
      if (actions.onRetry != null) {
        await actions.onRetry!();
      }
      _lastStatus = RecoveryAttemptStatus.succeeded;
      if (actions.dismissOnSuccess) {
        _onDismissRequested();
      }
      return RecoveryAttemptStatus.succeeded;
    } catch (recoveryError, stackTrace) {
      _lastStatus = RecoveryAttemptStatus.failed;
      _manager.handleError(
        recoveryError,
        stackTrace: stackTrace,
        source: ErrorSource.manual,
        explicitType: AppErrorType.custom,
        message: 'Exception inside recovery callback',
      );
      return RecoveryAttemptStatus.failed;
    } finally {
      _isRecovering = false;
      notifyListeners();
    }
  }

  /// Executes the developer-configured home navigation action and dismisses
  /// the active error screen.
  void goHome(BuildContext? context, ErrorGuardActions actions) {
    try {
      if (actions.onGoHome != null) {
        actions.onGoHome!();
      } else if (actions.homeRouteName != null) {
        final navigator =
            actions.navigatorKey?.currentState ??
            (context != null ? Navigator.maybeOf(context) : null);
        navigator?.pushNamedAndRemoveUntil(
          actions.homeRouteName!,
          (_) => false,
        );
      }
    } catch (navError, stackTrace) {
      _manager.handleError(
        navError,
        stackTrace: stackTrace,
        source: ErrorSource.manual,
        message: 'Exception inside goHome navigation callback',
      );
    } finally {
      _onDismissRequested();
    }
  }

  /// Invokes the configured support callback, if any.
  Future<void> contactSupport(
    AppErrorDetails error,
    ErrorGuardActions actions,
  ) async {
    final callback = actions.onContactSupport;
    if (callback == null) {
      return;
    }
    try {
      await callback(error);
    } catch (supportError, stackTrace) {
      _manager.handleError(
        supportError,
        stackTrace: stackTrace,
        source: ErrorSource.manual,
        message: 'Exception inside contactSupport callback',
      );
    }
  }
}
