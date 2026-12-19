import 'package:dio/dio.dart';

import '../error/app_exception.dart';

const String dummyJsonBaseUrl = 'https://dummyjson.com';

/// Creates a pre-configured [Dio] instance with explicit timeouts.
Dio createDioClient({
  String baseUrl = dummyJsonBaseUrl,
  Duration connectTimeout = const Duration(seconds: 10),
  Duration receiveTimeout = const Duration(seconds: 10),
  Duration sendTimeout = const Duration(seconds: 10),
}) {
  return Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
      sendTimeout: sendTimeout,
      headers: const {'Content-Type': 'application/json'},
      responseType: ResponseType.json,
    ),
  );
}

/// Maps a [DioException] to a typed [AppException].
AppException mapDioException(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return TimeoutAppException(
        'Request timed out. Please check your connection and try again.',
        error,
      );
    case DioExceptionType.connectionError:
      return NetworkException(
        'Unable to reach the server. Check your internet connection.',
        error,
      );
    case DioExceptionType.cancel:
      return CancelledRequestException('Request was cancelled.', error);
    case DioExceptionType.badResponse:
      final statusCode = error.response?.statusCode;
      final serverMessage = _extractServerMessage(error.response?.data);
      return ServerException(
        serverMessage ??
            'Server returned an error${statusCode != null ? ' ($statusCode)' : ''}.',
        statusCode: statusCode,
        cause: error,
      );
    case DioExceptionType.badCertificate:
      return ServerException('SSL certificate verification failed.', cause: error);
    case DioExceptionType.unknown:
      return NetworkException(
        'Network error occurred. Please try again.',
        error,
      );
  }
}

String? _extractServerMessage(Object? data) {
  if (data is Map<String, dynamic>) {
    final message = data['message'];
    if (message is String && message.trim().isNotEmpty) {
      return message.trim();
    }
  }
  return null;
}
