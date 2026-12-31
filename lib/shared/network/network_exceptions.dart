class NetworkRequestException implements Exception {
  const NetworkRequestException(this.message, {this.isTimeout = false});

  final String message;
  final bool isTimeout;

  @override
  String toString() => 'NetworkRequestException: $message';
}

class RemoteResponseException implements Exception {
  const RemoteResponseException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => '$runtimeType: $message';
}

class ResourceNotFoundException extends RemoteResponseException {
  const ResourceNotFoundException(super.message);
}

/// The OAuth server refused a code or refresh token: signing in again is
/// the only way on.
class InvalidGrantException extends RemoteResponseException {
  const InvalidGrantException(super.message);
}
