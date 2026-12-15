import 'platform_error_inspector_stub.dart'
    if (dart.library.io) 'platform_error_inspector_io.dart'
    as impl;

/// Platform-aware helper for inspecting native IO/network exception types
/// without importing `dart:io` unconditionally (preserving Web compatibility).
class PlatformErrorInspector {
  PlatformErrorInspector._();

  /// Returns `true` if [exception] is a platform network/socket/HTTP exception.
  static bool isPlatformNetworkException(Object exception) {
    return impl.isPlatformNetworkException(exception);
  }
}
