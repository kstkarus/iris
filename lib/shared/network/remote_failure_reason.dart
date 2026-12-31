import 'dart:async';

import 'package:iris/shared/network/network_exceptions.dart';

/// User-meaningful reason a remote source, episode list, or stream failed.
enum RemoteFailureReason {
  /// Connection, DNS, or TLS failed, or the device appears offline.
  network,

  /// The remote server did not answer in time.
  timeout,

  /// The server refused the request (HTTP 403/451/429 — geo-block, VPN
  /// needed, or rate limit).
  blocked,

  /// The server returned an error (HTTP 5xx) or an unexpected response.
  serverError,

  /// The requested title, episode, or video is no longer available.
  unavailable,

  /// Any other unexpected error.
  unknown,
}

/// Maps low-level network/response exceptions onto a [RemoteFailureReason].
RemoteFailureReason classifyRemoteError(Object error) {
  if (error is TimeoutException) return RemoteFailureReason.timeout;
  if (error is NetworkRequestException) {
    return error.isTimeout
        ? RemoteFailureReason.timeout
        : RemoteFailureReason.network;
  }
  if (error is ResourceNotFoundException) {
    return RemoteFailureReason.unavailable;
  }
  if (error is RemoteResponseException) {
    final status = error.statusCode;
    if (status == 403 || status == 451 || status == 429) {
      return RemoteFailureReason.blocked;
    }
    if (status == 404 || status == 410) {
      return RemoteFailureReason.unavailable;
    }
    return RemoteFailureReason.serverError;
  }
  return RemoteFailureReason.unknown;
}
