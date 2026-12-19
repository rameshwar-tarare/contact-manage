/// Base class for typed application exceptions thrown inside the data layer.
sealed class AppException implements Exception {
  const AppException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

final class NetworkException extends AppException {
  const NetworkException([
    super.message = 'No internet connection.',
    Object? cause,
  ]) : super(cause: cause);
}

final class TimeoutAppException extends AppException {
  const TimeoutAppException([
    super.message = 'The request timed out. Please try again.',
    Object? cause,
  ]) : super(cause: cause);
}

final class ServerException extends AppException {
  const ServerException(
    super.message, {
    this.statusCode,
    super.cause,
  });

  final int? statusCode;
}

final class CancelledRequestException extends AppException {
  const CancelledRequestException([
    super.message = 'Request was cancelled.',
    Object? cause,
  ]) : super(cause: cause);
}

final class CacheException extends AppException {
  const CacheException(
    super.message, {
    super.cause,
  });
}

final class UnknownAppException extends AppException {
  const UnknownAppException([
    super.message = 'An unexpected error occurred.',
    Object? cause,
  ]) : super(cause: cause);
}
