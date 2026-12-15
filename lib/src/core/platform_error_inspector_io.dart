import 'dart:io';

/// Returns `true` when [exception] is a `dart:io` network or transport error.
bool isPlatformNetworkException(Object exception) {
  return exception is SocketException ||
      exception is HttpException ||
      exception is HandshakeException ||
      exception is TlsException ||
      exception is WebSocketException;
}
