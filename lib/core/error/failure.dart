import 'package:equatable/equatable.dart';

import 'app_exception.dart';

/// Immutable domain-level failure surfaced to the presentation layer.
sealed class Failure extends Equatable {
  const Failure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

final class NetworkFailure extends Failure {
  const NetworkFailure([
    super.message = 'No internet connection. Showing offline data.',
  ]);
}

final class TimeoutFailure extends Failure {
  const TimeoutFailure([
    super.message = 'The request timed out. Please try again.',
  ]);
}

final class ServerFailure extends Failure {
  const ServerFailure(super.message, {this.statusCode});

  final int? statusCode;

  @override
  List<Object?> get props => [message, statusCode];
}

final class CacheFailure extends Failure {
  const CacheFailure([
    super.message = 'Unable to read or write local storage.',
  ]);
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

final class UnknownFailure extends Failure {
  const UnknownFailure([
    super.message = 'Something went wrong. Please try again.',
  ]);
}

/// Converts data-layer exceptions into typed domain [Failure]s.
Failure mapExceptionToFailure(Object error) {
  return switch (error) {
    NetworkException(:final message) => NetworkFailure(message),
    TimeoutAppException(:final message) => TimeoutFailure(message),
    ServerException(:final message, :final statusCode) =>
      ServerFailure(message, statusCode: statusCode),
    CacheException(:final message) => CacheFailure(message),
    UnknownAppException(:final message) => UnknownFailure(message),
    Failure() => error,
    _ => UnknownFailure(error.toString()),
  };
}
