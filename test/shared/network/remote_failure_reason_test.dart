import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:iris/shared/network/network_exceptions.dart';
import 'package:iris/shared/network/remote_failure_reason.dart';

void main() {
  test(
    'classifies timeouts, connection errors, HTTP statuses, and unknown',
    () {
      expect(
        classifyRemoteError(TimeoutException('slow')),
        RemoteFailureReason.timeout,
      );
      expect(
        classifyRemoteError(
          const NetworkRequestException('timed out', isTimeout: true),
        ),
        RemoteFailureReason.timeout,
      );
      expect(
        classifyRemoteError(const NetworkRequestException('offline')),
        RemoteFailureReason.network,
      );
      expect(
        classifyRemoteError(const ResourceNotFoundException('missing')),
        RemoteFailureReason.unavailable,
      );
      for (final status in [403, 429, 451]) {
        expect(
          classifyRemoteError(
            RemoteResponseException('refused', statusCode: status),
          ),
          RemoteFailureReason.blocked,
        );
      }
      for (final status in [404, 410]) {
        expect(
          classifyRemoteError(
            RemoteResponseException('gone', statusCode: status),
          ),
          RemoteFailureReason.unavailable,
        );
      }
      expect(
        classifyRemoteError(
          const RemoteResponseException('bad', statusCode: 502),
        ),
        RemoteFailureReason.serverError,
      );
      expect(
        classifyRemoteError(const RemoteResponseException('invalid JSON')),
        RemoteFailureReason.serverError,
      );
      expect(
        classifyRemoteError(StateError('unexpected')),
        RemoteFailureReason.unknown,
      );
    },
  );
}
