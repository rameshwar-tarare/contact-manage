import 'package:dio/dio.dart';

import '../../core/error/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../models/contact_model.dart';

/// Remote data source contract for DummyJSON users API.
abstract interface class ContactRemoteDataSource {
  Future<RemoteUsersPage> fetchUsers({required int limit, required int skip});

  Future<RemoteUsersPage> searchUsers({
    required String query,
    required int limit,
    required int skip,
    Object? cancelToken,
  });

  Future<ContactModel> fetchUserById(int remoteId);

  Future<ContactModel> createUser(Map<String, dynamic> payload);

  Future<ContactModel> updateUser(int remoteId, Map<String, dynamic> payload);

  Future<void> deleteUser(int remoteId);
}

class DummyJsonContactRemoteDataSource implements ContactRemoteDataSource {
  DummyJsonContactRemoteDataSource(this._dio);

  final Dio _dio;

  @override
  Future<RemoteUsersPage> fetchUsers({
    required int limit,
    required int skip,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users',
        queryParameters: {'limit': limit, 'skip': skip},
      );
      final data = response.data;
      if (data == null) {
        throw const ServerException('Empty response received from server.');
      }
      return RemoteUsersPage.fromJson(data);
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppException {
      rethrow;
    } catch (e) {
      throw UnknownAppException('Failed to parse contacts response.', e);
    }
  }

  @override
  Future<RemoteUsersPage> searchUsers({
    required String query,
    required int limit,
    required int skip,
    Object? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/search',
        queryParameters: {'q': query, 'limit': limit, 'skip': skip},
        cancelToken: cancelToken is CancelToken ? cancelToken : null,
      );
      final data = response.data;
      if (data == null) {
        throw const ServerException('Empty search response received.');
      }
      return RemoteUsersPage.fromJson(data);
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppException {
      rethrow;
    } catch (e) {
      throw UnknownAppException('Failed to parse search response.', e);
    }
  }

  @override
  Future<ContactModel> fetchUserById(int remoteId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/users/$remoteId');
      final data = response.data;
      if (data == null) {
        throw const ServerException('Empty user detail response received.');
      }
      return ContactModel.fromJson(data);
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppException {
      rethrow;
    } catch (e) {
      throw UnknownAppException('Failed to parse contact detail.', e);
    }
  }

  @override
  Future<ContactModel> createUser(Map<String, dynamic> payload) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/users/add',
        data: payload,
      );
      final data = response.data;
      if (data == null) {
        throw const ServerException('Empty response when creating contact.');
      }
      return ContactModel.fromJson(data);
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppException {
      rethrow;
    } catch (e) {
      throw UnknownAppException('Failed to create contact on server.', e);
    }
  }

  @override
  Future<ContactModel> updateUser(
    int remoteId,
    Map<String, dynamic> payload,
  ) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        '/users/$remoteId',
        data: payload,
      );
      final data = response.data;
      if (data == null) {
        throw const ServerException('Empty response when updating contact.');
      }
      return ContactModel.fromJson(data);
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppException {
      rethrow;
    } catch (e) {
      throw UnknownAppException('Failed to update contact on server.', e);
    }
  }

  @override
  Future<void> deleteUser(int remoteId) async {
    try {
      await _dio.delete<Map<String, dynamic>>('/users/$remoteId');
    } on DioException catch (e) {
      throw mapDioException(e);
    } on AppException {
      rethrow;
    } catch (e) {
      throw UnknownAppException('Failed to delete contact on server.', e);
    }
  }
}
