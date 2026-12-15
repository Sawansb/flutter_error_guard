import 'package:flutter/widgets.dart';

/// Minimal, dependency-free local fallback widget used when a subtree fails to build.
///
/// Designed to operate safely even when ancestors such as `MaterialApp`,
/// `Theme`, `MediaQuery`, or `Directionality` are unavailable or damaged, and
/// under arbitrarily tight layout constraints.
class DefaultWidgetErrorFallback extends StatelessWidget {
  /// Optional framework error details from the failed build.
  final FlutterErrorDetails? details;

  /// Whether technical diagnostic details may be shown (for example in debug mode).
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

    final content = LayoutBuilder(
      builder: (context, constraints) {
        final isCompact =
            (constraints.hasBoundedWidth && constraints.maxWidth < 120) ||
            (constraints.hasBoundedHeight && constraints.maxHeight < 64);

        final message = _resolveMessage();

        return Container(
          padding: EdgeInsets.all(isCompact ? 4 : 12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF3F2),
            border: Border.all(color: const Color(0xFFE57373), width: 1),
            borderRadius: BorderRadius.circular(isCompact ? 4 : 8),
          ),
          child: Center(
            child: isCompact
                ? const Text(
                    '!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFB71C1C),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      decoration: TextDecoration.none,
                    ),
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Unable to display widget',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFFB71C1C),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            decoration: TextDecoration.none,
                          ),
                        ),
                        if (message != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            message,
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF5D4037),
                              fontSize: 11,
                              fontWeight: FontWeight.normal,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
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

  String? _resolveMessage() {
    if (!showDetails) {
      return null;
    }
    final flutterDetails = details;
    if (flutterDetails == null) {
      return null;
    }
    try {
      final text = flutterDetails.exceptionAsString().trim();
      return text.isEmpty ? null : text;
    } catch (_) {
      return flutterDetails.exception.runtimeType.toString();
    }
  }
}
