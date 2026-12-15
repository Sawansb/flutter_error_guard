import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/app_error_details.dart';

/// Callback signature for custom recovery or support actions that inspect
/// the active [AppErrorDetails].
typedef ErrorActionCallback = FutureOr<void> Function(AppErrorDetails error);

/// Configuration for developer-defined recovery actions displayed on the
/// full-screen error interface.
@immutable
class ErrorGuardActions {
  /// Explicit retry callback provided by the application.
  ///
  /// When `null`, no retry action is offered and failed operations are never
  /// automatically re-executed.
  final FutureOr<void> Function()? onRetry;

  /// Explicit navigation callback used to return the user to a safe home screen.
  final VoidCallback? onGoHome;

  /// Optional named route navigated to when [onGoHome] is omitted.
  final String? homeRouteName;

  /// Optional navigator key used with [homeRouteName] when navigating home.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Optional callback invoked when the user taps Contact Support.
  final ErrorActionCallback? onContactSupport;

  /// Optional callback invoked to reset application state before/during recovery.
  final ErrorActionCallback? onResetState;

  /// Whether a successful [onRetry] invocation automatically dismisses the
  /// active error screen. Defaults to `true`.
  final bool dismissOnSuccess;

  /// Maximum consecutive retry attempts allowed for a single error occurrence
  /// before retry is disabled to prevent recovery loops.
  final int maxRetryAttempts;

  /// Minimum interval enforced between consecutive retry attempts.
  final Duration retryCooldown;

  /// Creates an [ErrorGuardActions] configuration.
  const ErrorGuardActions({
    this.onRetry,
    this.onGoHome,
    this.homeRouteName,
    this.navigatorKey,
    this.onContactSupport,
    this.onResetState,
    this.dismissOnSuccess = true,
    this.maxRetryAttempts = 3,
    this.retryCooldown = const Duration(milliseconds: 400),
  });

  /// Whether a retry action has been configured.
  bool get hasRetryAction => onRetry != null || onResetState != null;

  /// Whether a home navigation action has been configured.
  bool get hasHomeAction => onGoHome != null || homeRouteName != null;

  /// Whether a support contact action has been configured.
  bool get hasSupportAction => onContactSupport != null;
}
