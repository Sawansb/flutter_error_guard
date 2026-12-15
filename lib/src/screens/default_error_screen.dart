import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/app_error_details.dart';
import '../recovery/error_guard_actions.dart';
import '../recovery/error_recovery.dart';

/// Modern, responsive default full-screen error recovery UI provided by
/// `flutter_error_guard`.
///
/// Adapts automatically to light and dark themes, supports explicit recovery
/// actions (`Try Again`, `Go to Home`, `Contact Support`), and hides internal
/// exception details and stack traces in production unless explicitly enabled.
class DefaultErrorScreen extends StatefulWidget {
  /// Normalized error details associated with the current failure.
  final AppErrorDetails error;

  /// Optional stack trace captured for [error].
  final StackTrace? stackTrace;

  /// Recovery actions configured by the application.
  final ErrorGuardActions actions;

  /// Optional recovery controller managing retry throttling and attempts.
  final ErrorRecovery? recovery;

  /// Callback invoked when the user dismisses the error screen.
  final VoidCallback? onDismiss;

  /// Whether technical details (error ID, type, summary, stack trace) may be
  /// expanded and inspected. Defaults to `kDebugMode`.
  final bool showDetails;

  /// Optional title override.
  final String title;

  /// Optional description override.
  final String description;

  /// Creates a [DefaultErrorScreen].
  const DefaultErrorScreen({
    super.key,
    required this.error,
    this.stackTrace,
    this.actions = const ErrorGuardActions(),
    this.recovery,
    this.onDismiss,
    this.showDetails = kDebugMode,
    this.title = 'Something went wrong',
    this.description =
        "We encountered an unexpected issue. Don't worry, you can try again.",
  });

  @override
  State<DefaultErrorScreen> createState() => _DefaultErrorScreenState();
}

class _DefaultErrorScreenState extends State<DefaultErrorScreen> {
  bool _detailsExpanded = false;

  @override
  Widget build(BuildContext context) {
    final recovery = widget.recovery;
    if (recovery != null) {
      return ListenableBuilder(
        listenable: recovery,
        builder: (context, _) => _buildScaffoldBody(context, recovery),
      );
    }
    return _buildScaffoldBody(context, null);
  }

  Widget _buildScaffoldBody(BuildContext context, ErrorRecovery? recovery) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final isRecovering = recovery?.isRecovering ?? false;
    final canRetry =
        recovery?.canRetry(widget.actions) ?? widget.actions.hasRetryAction;
    final retryExhausted =
        widget.actions.hasRetryAction && recovery != null && !canRetry;

    final effectiveTrace = widget.stackTrace ?? widget.error.stackTrace;
    final canShowDismiss =
        widget.onDismiss != null &&
        (!widget.actions.hasRetryAction && !widget.actions.hasHomeAction ||
            retryExhausted);

    return Material(
      color: colorScheme.surface,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer.withValues(
                              alpha: isDark ? 0.35 : 0.7,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.error_outline_rounded,
                            size: 40,
                            color: colorScheme.error,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.description,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                      if (retryExhausted) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Maximum retry attempts reached. Please return home or contact support.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.error,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 28),
                      if (widget.actions.hasRetryAction)
                        FilledButton.icon(
                          onPressed: (isRecovering || !canRetry)
                              ? null
                              : () => _handleRetry(recovery),
                          icon: isRecovering
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colorScheme.onPrimary,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded),
                          label: Text(
                            isRecovering ? 'Retrying...' : 'Try Again',
                          ),
                        ),
                      if (widget.actions.hasHomeAction) ...[
                        if (widget.actions.hasRetryAction)
                          const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: isRecovering
                              ? null
                              : () => _handleGoHome(context, recovery),
                          icon: const Icon(Icons.home_outlined),
                          label: const Text('Go to Home'),
                        ),
                      ],
                      if (widget.actions.hasSupportAction) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: isRecovering
                              ? null
                              : () => _handleSupport(recovery),
                          icon: const Icon(Icons.support_agent_outlined),
                          label: const Text('Contact Support'),
                        ),
                      ],
                      if (canShowDismiss) ...[
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: widget.onDismiss,
                          child: const Text('Dismiss'),
                        ),
                      ],
                      if (widget.showDetails) ...[
                        const SizedBox(height: 24),
                        _TechnicalDetailsPanel(
                          error: widget.error,
                          stackTrace: effectiveTrace,
                          expanded: _detailsExpanded,
                          onToggle: () {
                            setState(() {
                              _detailsExpanded = !_detailsExpanded;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _handleRetry(ErrorRecovery? recovery) async {
    if (recovery != null) {
      await recovery.retry(widget.error, widget.actions);
      return;
    }
    if (widget.actions.onResetState != null) {
      await widget.actions.onResetState!(widget.error);
    }
    if (widget.actions.onRetry != null) {
      await widget.actions.onRetry!();
    }
    if (widget.actions.dismissOnSuccess) {
      widget.onDismiss?.call();
    }
  }

  void _handleGoHome(BuildContext context, ErrorRecovery? recovery) {
    if (recovery != null) {
      recovery.goHome(context, widget.actions);
      return;
    }
    widget.actions.onGoHome?.call();
    widget.onDismiss?.call();
  }

  Future<void> _handleSupport(ErrorRecovery? recovery) async {
    if (recovery != null) {
      await recovery.contactSupport(widget.error, widget.actions);
      return;
    }
    await widget.actions.onContactSupport?.call(widget.error);
  }
}

class _TechnicalDetailsPanel extends StatelessWidget {
  final AppErrorDetails error;
  final StackTrace? stackTrace;
  final bool expanded;
  final VoidCallback onToggle;

  const _TechnicalDetailsPanel({
    required this.error,
    required this.stackTrace,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.bug_report_outlined,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Technical Details',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                  Icon(
                    expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Text(
                    'ID: ${error.id}\n'
                    'Type: ${error.type.name} (${error.severity.name})\n'
                    'Summary: ${error.summary}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (stackTrace != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxHeight: 160),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SingleChildScrollView(
                        child: Text(
                          stackTrace.toString(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
