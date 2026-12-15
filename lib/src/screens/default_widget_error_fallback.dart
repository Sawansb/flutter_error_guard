import 'dart:ui';

import 'package:flutter/widgets.dart';

/// Minimal, dependency-free local fallback widget used when a subtree fails to build.
///
/// Designed to operate safely even when ancestors such as `MaterialApp`,
/// `Theme`, `MediaQuery`, or `Directionality` are unavailable or damaged, and
/// under arbitrarily tight layout constraints.
class DefaultWidgetErrorFallback extends StatelessWidget {
  /// Optional framework error details from the failed build.
  final FlutterErrorDetails? details;

  /// Whether diagnostic reference text may be shown.
  final bool showDetails;

  /// Creates a [DefaultWidgetErrorFallback].
  const DefaultWidgetErrorFallback({
    super.key,
    this.details,
    this.showDetails = false,
  });

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.maybeOf(context) ?? TextDirection.ltr;
    final brightness =
        MediaQuery.maybePlatformBrightnessOf(context) ??
        PlatformDispatcher.instance.platformBrightness;
    final isDark = brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF1A222D) : const Color(0xFFF4F7FA);
    final borderColor = isDark
        ? const Color(0xFF2D394A)
        : const Color(0xFFD5DFEA);
    final badgeColor = isDark
        ? const Color(0xFF253244)
        : const Color(0xFFE3ECF7);
    final accentColor = isDark
        ? const Color(0xFF7CB2FF)
        : const Color(0xFF3B76D9);
    final titleColor = isDark
        ? const Color(0xFFE2E8F0)
        : const Color(0xFF1E293B);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final isCompact =
            (constraints.hasBoundedWidth && constraints.maxWidth < 120) ||
            (constraints.hasBoundedHeight && constraints.maxHeight < 64);

        return Container(
          padding: EdgeInsets.all(isCompact ? 4 : 14),
          decoration: BoxDecoration(
            color: bgColor,
            border: Border.all(color: borderColor, width: 1),
            borderRadius: BorderRadius.circular(isCompact ? 6 : 12),
          ),
          child: Center(
            child: isCompact
                ? Text(
                    '!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      decoration: TextDecoration.none,
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: badgeColor,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: CustomPaint(
                              size: const Size(14, 14),
                              painter: _CalmInfoGlyphPainter(
                                color: accentColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Unable to display widget',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: titleColor,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'This section hit a temporary hiccup.',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: subColor,
                            fontSize: 11,
                            fontWeight: FontWeight.normal,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        );
      },
    );

    if (Directionality.maybeOf(context) != null) {
      return content;
    }

    return Directionality(textDirection: textDirection, child: content);
  }
}

class _CalmInfoGlyphPainter extends CustomPainter {
  final Color color;

  const _CalmInfoGlyphPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final dotPaint = Paint()..color = color;
    canvas.drawCircle(Offset(cx, size.height * 0.25), 1.3, dotPaint);

    final stemPaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx, size.height * 0.45),
      Offset(cx, size.height * 0.80),
      stemPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CalmInfoGlyphPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
