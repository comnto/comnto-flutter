// Internal; not exported.
// ignore_for_file: public_member_api_docs

import 'dart:async';

import 'package:http/http.dart' as http;

import '../generated/api.dart';
import 'errors.dart';

/// How long a request may take before it fails as a network error. Uploads
/// keep their own, longer limit.
const requestTimeout = Duration(seconds: 30);

/// Runs a raw API call, turning transport failures into [ComntoException].
/// [ApiException] passes through so callers can look at the server's code.
/// Gives up after [timeout] (none when null); the request itself is not
/// aborted, its answer is ignored.
Future<T> send<T>(
  Future<T> Function() call, {
  Duration? timeout = requestTimeout,
}) async {
  try {
    final request = call();
    return await (timeout == null ? request : request.timeout(timeout));
  } on TimeoutException {
    throw const ComntoException(
      ComntoErrorCode.network,
      message: 'The request timed out',
    );
  } on ApiException {
    rethrow;
  } on ApiFormatException catch (e) {
    throw ComntoException(
      ComntoErrorCode.invalidResponse,
      message: '${e.cause}',
      statusCode: e.statusCode,
    );
  } on http.RequestAbortedException {
    throw const ComntoException(ComntoErrorCode.cancelled);
  } on ComntoException {
    rethrow;
  } on Exception catch (e) {
    throw ComntoException(ComntoErrorCode.network, message: '$e');
  }
}

/// Runs [body], turning an [ApiException] into a [ComntoException].
Future<T> guard<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on ApiException catch (e) {
    throw exceptionFromApi(e);
  }
}
