import 'package:contactmanager/core/error/app_exception.dart';
import 'package:contactmanager/data/datasources/contact_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockDio extends Mock implements Dio {}

void main() {
  late MockDio dio;
  late DummyJsonContactRemoteDataSource dataSource;

  setUp(() {
    dio = MockDio();
    dataSource = DummyJsonContactRemoteDataSource(dio);
  });

  test('fetchUsers parses paginated response', () async {
    when(
      () => dio.get<Map<String, dynamic>>(
        '/users',
        queryParameters: {'limit': 2, 'skip': 0},
      ),
    ).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: '/users'),
        statusCode: 200,
        data: {
          'users': [
            {'id': 1, 'firstName': 'Emily', 'lastName': 'Johnson'},
          ],
          'total': 10,
          'skip': 0,
          'limit': 2,
        },
      ),
    );

    final page = await dataSource.fetchUsers(limit: 2, skip: 0);
    expect(page.total, 10);
    expect(page.users.first.firstName, 'Emily');
    expect(page.hasMore, isTrue);
  });

  test('maps timeout DioException to TimeoutAppException', () async {
    when(
      () => dio.get<Map<String, dynamic>>(
        '/users',
        queryParameters: any(named: 'queryParameters'),
      ),
    ).thenThrow(
      DioException(
        requestOptions: RequestOptions(path: '/users'),
        type: DioExceptionType.connectionTimeout,
      ),
    );

    expect(
      () => dataSource.fetchUsers(limit: 20, skip: 0),
      throwsA(isA<TimeoutAppException>()),
    );
  });

  test('maps cancelled search DioException to CancelledRequestException', () async {
    final token = CancelToken();
    when(
      () => dio.get<Map<String, dynamic>>(
        '/users/search',
        queryParameters: any(named: 'queryParameters'),
        cancelToken: token,
      ),
    ).thenThrow(
      DioException(
        requestOptions: RequestOptions(path: '/users/search'),
        type: DioExceptionType.cancel,
      ),
    );

    expect(
      () => dataSource.searchUsers(
        query: 'em',
        limit: 20,
        skip: 0,
        cancelToken: token,
      ),
      throwsA(isA<CancelledRequestException>()),
    );
  });

  test('createUser, updateUser, deleteUser call expected DummyJSON routes', () async {
    when(
      () => dio.post<Map<String, dynamic>>('/users/add', data: any(named: 'data')),
    ).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: '/users/add'),
        statusCode: 201,
        data: {'id': 209, 'firstName': 'Ada'},
      ),
    );
    when(
      () => dio.put<Map<String, dynamic>>('/users/1', data: any(named: 'data')),
    ).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: '/users/1'),
        statusCode: 200,
        data: {'id': 1, 'firstName': 'Ada'},
      ),
    );
    when(
      () => dio.delete<Map<String, dynamic>>('/users/1'),
    ).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: '/users/1'),
        statusCode: 200,
        data: {'id': 1, 'isDeleted': true},
      ),
    );

    final created = await dataSource.createUser({'firstName': 'Ada'});
    final updated = await dataSource.updateUser(1, {'firstName': 'Ada'});
    await dataSource.deleteUser(1);

    expect(created.id, 209);
    expect(updated.firstName, 'Ada');
    verify(() => dio.delete<Map<String, dynamic>>('/users/1')).called(1);
  });
}
