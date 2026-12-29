import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Whether [e] certainly happened before the server got the request, so that
/// sending it again cannot be charged twice: no connection was made in time,
/// the host name was not found, or the connection was refused.
///
/// A browser reports neither the cause of a failure nor when it happened (its
/// connection timeout also runs while the server works), so there it is never
/// certain.
bool neverReachedServer(DioException e, {bool isWeb = kIsWeb}) {
  if (isWeb) return false;
  if (e.type == DioExceptionType.connectionTimeout) return true;
  final cause = e.error;
  if (e.type != DioExceptionType.connectionError ||
      cause is! SocketException) {
    return false;
  }
  return cause.message.startsWith('Failed host lookup') ||
      _refusedCodes.contains(cause.osError?.errorCode);
}

/// "Connection refused" on macOS / iOS, Linux / Android and Windows (two).
/// The text is translated by the system, so it can't be compared.
const _refusedCodes = {61, 111, 10061, 1225};

/// Whether [error] leaves open if the server did the work, and charged for it:
/// a timeout or a lost connection without an answer.
bool mayHaveBeenCharged(Object error, {bool isWeb = kIsWeb}) =>
    error is DioException &&
    error.response == null &&
    error.type != DioExceptionType.cancel &&
    error.type != DioExceptionType.badCertificate &&
    error.error is! HandshakeException &&
    !neverReachedServer(error, isWeb: isWeb);
