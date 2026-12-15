import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../models/app_error_details.dart';
import '../recovery/error_guard_actions.dart';
import '../recovery/error_recovery.dart';

/// Calm, friendly, non-fatal recovery screen provided by `flutter_error_guard`.
///
/// Built solely on `package:flutter/widgets.dart` so it adapts cleanly to
/// light and dark mode without requiring a `MaterialApp` or `Theme` ancestor,
/// and intentionally omits scary command-line stack traces or raw exception
/// dumps from end-user UI.
class DefaultErrorScreen extends StatefulWidget {
  /// Normalized error details associated with the current interruption.
  final AppErrorDetails error;

  /// Optional stack trace captured for [error] (retained for API compatibility;
  /// never rendered as command-line output on screen).
  final StackTrace? stackTrace;

  /// Recovery actions configured by the application.
  final ErrorGuardActions actions;

  /// Optional recovery controller managing retry throttling and attempts.
  final ErrorRecovery? recovery;

  /// Callback invoked when the user dismisses the recovery screen.
  final VoidCallback? onDismiss;

  /// Whether a subtle non-technical support reference ID chip may be shown.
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
    this.showDetails = false,
    this.title = 'Something went wrong',
    this.description =
        'This part of the app hit a small hiccup. Your data is safe — you can try again or head back home.',
  });

  @override
  State<DefaultErrorScreen> createState() => _DefaultErrorScreenState();
}

class _DefaultErrorScreenState extends State<DefaultErrorScreen> {
  @override
  Widget build(BuildContext context) {
    final recovery = widget.recovery;
    if (recovery != null) {
      return ListenableBuilder(
        listenable: recovery,
        builder: (context, _) => _buildScreen(context, recovery),
      );
    }
    return _buildScreen(context, null);
  }

  Widget _buildScreen(BuildContext context, ErrorRecovery? recovery) {
    final brightness =
        MediaQuery.maybePlatformBrightnessOf(context) ??
        PlatformDispatcher.instance.platformBrightness;
    final palette = brightness == Brightness.dark
        ? _ScreenPalette.dark
        : _ScreenPalette.light;

    final isRecovering = recovery?.isRecovering ?? false;
    final canRetry =
        recovery?.canRetry(widget.actions) ?? widget.actions.hasRetryAction;
    final retryExhausted =
        widget.actions.hasRetryAction && recovery != null && !canRetry;

    final canShowDismiss =
        widget.onDismiss != null &&
        (!widget.actions.hasRetryAction && !widget.actions.hasHomeAction ||
            retryExhausted);

    return ColoredBox(
      color: palette.backdrop,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                decoration: BoxDecoration(
                  color: palette.cardBackground,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: palette.cardBorder, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: palette.shadow,
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: palette.badgeBackground,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: CustomPaint(
                            size: const Size(34, 34),
                            painter: _CalmRefreshBadgePainter(
                              color: palette.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.titleText,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.description,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.bodyText,
                        fontSize: 15,
                        height: 1.5,
                        fontWeight: FontWeight.w400,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    if (retryExhausted) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: palette.noticeBackground,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Still having trouble loading this step. Try returning home or reaching out to support.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.noticeText,
                            fontSize: 13,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    if (widget.actions.hasRetryAction)
                      _PrimaryActionButton(
                        label: isRecovering ? 'Retrying...' : 'Try Again',
                        enabled: !isRecovering && canRetry,
                        isLoading: isRecovering,
                        palette: palette,
                        onTap: () => _handleRetry(recovery),
                      ),
                    if (widget.actions.hasHomeAction) ...[
                      if (widget.actions.hasRetryAction)
                        const SizedBox(height: 10),
                      _SecondaryActionButton(
                        label: 'Go to Home',
                        enabled: !isRecovering,
                        palette: palette,
                        onTap: () => _handleGoHome(context, recovery),
                      ),
                    ],
                    if (widget.actions.hasSupportAction) ...[
                      const SizedBox(height: 8),
                      _SubtleActionButton(
                        label: 'Contact Support',
                        enabled: !isRecovering,
                        color: palette.accent,
                        onTap: () => _handleSupport(recovery),
                      ),
                    ],
                    if (canShowDismiss) ...[
                      const SizedBox(height: 8),
                      _SubtleActionButton(
                        label: 'Dismiss',
                        enabled: true,
                        color: palette.mutedText,
                        onTap: widget.onDismiss,
                      ),
                    ],
                    const SizedBox(height: 18),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: palette.pillBackground,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          widget.showDetails
                              ? 'Reference: ${widget.error.id}'
                              : 'Your data is safe • Safe to continue',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: palette.mutedText,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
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

class _ScreenPalette {
  final Color backdrop;
  final Color cardBackground;
  final Color cardBorder;
  final Color shadow;
  final Color badgeBackground;
  final Color accent;
  final Color titleText;
  final Color bodyText;
  final Color mutedText;
  final Color primaryButtonBg;
  final Color primaryButtonDisabledBg;
  final Color primaryButtonText;
  final Color secondaryButtonBorder;
  final Color secondaryButtonText;
  final Color pillBackground;
  final Color noticeBackground;
  final Color noticeText;

  const _ScreenPalette({
    required this.backdrop,
    required this.cardBackground,
    required this.cardBorder,
    required this.shadow,
    required this.badgeBackground,
    required this.accent,
    required this.titleText,
    required this.bodyText,
    required this.mutedText,
    required this.primaryButtonBg,
    required this.primaryButtonDisabledBg,
    required this.primaryButtonText,
    required this.secondaryButtonBorder,
    required this.secondaryButtonText,
    required this.pillBackground,
    required this.noticeBackground,
    required this.noticeText,
  });

  static const light = _ScreenPalette(
    backdrop: Color(0xFFF4F7FB),
    cardBackground: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE2E8F0),
    shadow: Color(0x140F172A),
    badgeBackground: Color(0xFFEAF2FF),
    accent: Color(0xFF2563EB),
    titleText: Color(0xFF0F172A),
    bodyText: Color(0xFF475569),
    mutedText: Color(0xFF64748B),
    primaryButtonBg: Color(0xFF2563EB),
    primaryButtonDisabledBg: Color(0xFF93C5FD),
    primaryButtonText: Color(0xFFFFFFFF),
    secondaryButtonBorder: Color(0xFFCBD5E1),
    secondaryButtonText: Color(0xFF1E293B),
    pillBackground: Color(0xFFF1F5F9),
    noticeBackground: Color(0xFFFFFBEB),
    noticeText: Color(0xFF92400E),
  );

  static const dark = _ScreenPalette(
    backdrop: Color(0xFF0B111A),
    cardBackground: Color(0xFF151E2B),
    cardBorder: Color(0xFF253245),
    shadow: Color(0x40000000),
    badgeBackground: Color(0xFF1D2C44),
    accent: Color(0xFF60A5FA),
    titleText: Color(0xFFF8FAFC),
    bodyText: Color(0xFFCBD5E1),
    mutedText: Color(0xFF94A3B8),
    primaryButtonBg: Color(0xFF3B82F6),
    primaryButtonDisabledBg: Color(0xFF1E3A5F),
    primaryButtonText: Color(0xFFFFFFFF),
    secondaryButtonBorder: Color(0xFF334155),
    secondaryButtonText: Color(0xFFE2E8F0),
    pillBackground: Color(0xFF1E293B),
    noticeBackground: Color(0xFF2A2211),
    noticeText: Color(0xFFFCD34D),
  );
}

class _PrimaryActionButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final bool isLoading;
  final _ScreenPalette palette;
  final VoidCallback onTap;

  const _PrimaryActionButton({
    required this.label,
    required this.enabled,
    required this.isLoading,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: enabled
                  ? palette.primaryButtonBg
                  : palette.primaryButtonDisabledBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isLoading) ...[
                  _RecoverySpinner(color: palette.primaryButtonText),
                  const SizedBox(width: 10),
                ],
                Text(
                  label,
                  style: TextStyle(
                    color: palette.primaryButtonText,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.none,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecoverySpinner extends StatefulWidget {
  final Color color;

  const _RecoverySpinner({required this.color});

  @override
  State<_RecoverySpinner> createState() => _RecoverySpinnerState();
}

class _RecoverySpinnerState extends State<_RecoverySpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: CustomPaint(
        size: const Size(16, 16),
        painter: _SpinnerPainter(color: widget.color),
      ),
    );
  }
}

class _SecondaryActionButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final _ScreenPalette palette;
  final VoidCallback onTap;

  const _SecondaryActionButton({
    required this.label,
    required this.enabled,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: palette.secondaryButtonBorder,
                  width: 1.2,
                ),
              ),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.secondaryButtonText,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SubtleActionButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final Color color;
  final VoidCallback? onTap;

  const _SubtleActionButton({
    required this.label,
    required this.enabled,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled && onTap != null,
      label: label,
      child: MouseRegion(
        cursor: (enabled && onTap != null)
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: enabled ? onTap : null,
          child: Opacity(
            opacity: enabled ? 1.0 : 0.5,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CalmRefreshBadgePainter extends CustomPainter {
  final Color color;

  const _CalmRefreshBadgePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.36;

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi * 0.72,
      math.pi * 1.55,
      false,
      arcPaint,
    );

    final arrowTip = Offset(
      center.dx + radius * math.cos(math.pi * 0.83),
      center.dy + radius * math.sin(math.pi * 0.83),
    );
    final arrowPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(arrowTip.dx - 4.5, arrowTip.dy - 2.5)
      ..lineTo(arrowTip.dx, arrowTip.dy + 2.5)
      ..lineTo(arrowTip.dx + 5.0, arrowTip.dy - 1.5);
    canvas.drawPath(path, arrowPaint);
  }

  @override
  bool shouldRepaint(covariant _CalmRefreshBadgePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _SpinnerPainter extends CustomPainter {
  final Color color;

  const _SpinnerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(Offset.zero & size, 0, math.pi * 1.45, false, paint);
  }

  @override
  bool shouldRepaint(covariant _SpinnerPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
