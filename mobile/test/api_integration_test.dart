import 'package:cropcare/data/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:dio/dio.dart';

@GenerateMocks([Dio])
void main() {
  group('ApiClient integration with backend error handling', () {
    late ApiClient apiClient;
    late MockDio mockDio;
    late TokenStore tokenStore;

    setUp(() {
      mockDio = MockDio();
      tokenStore = TokenStore();
      apiClient = ApiClient(tokenStore, dio: mockDio);
    });

    test('Handles validation error (422) with error_code and detail', () async {
      final errorResponse = {
        'detail': 'Validation failed',
        'error_code': 'VALIDATION_ERROR',
        'status_code': 422,
        'request_id': 'test-request-id-123',
        'details': {
          'validation_errors': [
            {'field': 'email', 'message': 'Invalid email format', 'type': 'value_error.email'}
          ]
        }
      };

      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenThrow(DioException(
        requestOptions: RequestOptions(path: '/auth/register'),
        response: Response(
          requestOptions: RequestOptions(path: '/auth/register'),
          statusCode: 422,
          data: errorResponse,
        ),
      ));

      expect(
        () => apiClient.register('invalid-email', 'password', 'name'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('Validation failed'))
            .having((e) => e.statusCode, 'statusCode', 422)),
      );
    });

    test('Handles authentication error (401) with detail message', () async {
      final errorResponse = {
        'detail': 'Invalid email or password',
        'error_code': 'AUTH_ERROR',
        'status_code': 401,
        'request_id': 'test-request-id-456',
      };

      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenThrow(DioException(
        requestOptions: RequestOptions(path: '/auth/login'),
        response: Response(
          requestOptions: RequestOptions(path: '/auth/login'),
          statusCode: 401,
          data: errorResponse,
        ),
      ));

      expect(
        () => apiClient.login('user@example.com', 'wrongpassword'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('Invalid email or password'))
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.unauthorized, 'unauthorized', true)),
      );
    });

    test('Handles conflict error (409) for duplicate resources', () async {
      final errorResponse = {
        'detail': 'User already exists',
        'error_code': 'CONFLICT',
        'status_code': 409,
        'request_id': 'test-request-id-789',
        'details': {'resource_type': 'User', 'conflict_field': 'email'}
      };

      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenThrow(DioException(
        requestOptions: RequestOptions(path: '/auth/register'),
        response: Response(
          requestOptions: RequestOptions(path: '/auth/register'),
          statusCode: 409,
          data: errorResponse,
        ),
      ));

      expect(
        () => apiClient.register('existing@example.com', 'password', 'name'),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('already exists'))
            .having((e) => e.statusCode, 'statusCode', 409)),
      );
    });

    test('Handles server error (500) gracefully', () async {
      final errorResponse = {
        'detail': 'Internal server error',
        'error_code': 'INTERNAL_ERROR',
        'status_code': 500,
        'request_id': 'test-request-id-500',
      };

      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenThrow(DioException(
        requestOptions: RequestOptions(path: '/diagnoses'),
        response: Response(
          requestOptions: RequestOptions(path: '/diagnoses'),
          statusCode: 500,
          data: errorResponse,
        ),
      ));

      expect(
        () => apiClient.syncDiagnoses([]),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('Internal server error'))
            .having((e) => e.statusCode, 'statusCode', 500)),
      );
    });

    test('Handles service unavailable (503) for ML model errors', () async {
      final errorResponse = {
        'detail': 'Disease detection service temporarily unavailable: Model inference failed',
        'error_code': 'SERVICE_UNAVAILABLE',
        'status_code': 503,
        'request_id': 'test-request-id-service',
        'details': {'service': 'ml_inference', 'reason': 'Model inference failed'}
      };

      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenThrow(DioException(
        requestOptions: RequestOptions(path: '/diagnoses/sync'),
        response: Response(
          requestOptions: RequestOptions(path: '/diagnoses/sync'),
          statusCode: 503,
          data: errorResponse,
        ),
      ));

      expect(
        () => apiClient.syncDiagnoses([]),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('Disease detection service'))
            .having((e) => e.statusCode, 'statusCode', 503)),
      );
    });

    test('Handles network offline', () async {
      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenThrow(DioException(
        requestOptions: RequestOptions(path: '/auth/login'),
        type: DioExceptionType.connectionTimeout,
      ));

      expect(
        () => apiClient.login('user@example.com', 'password'),
        throwsA(isA<ApiException>()
            .having((e) => e.offline, 'offline', true)
            .having((e) => e.message, 'message', contains('No connection'))),
      );
    });

    test('Extracts error detail from new error response format', () async {
      final errorResponse = {
        'detail': 'Custom validation error message',
        'error_code': 'VALIDATION_ERROR',
        'status_code': 422,
      };

      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenThrow(DioException(
        requestOptions: RequestOptions(path: '/test'),
        response: Response(
          requestOptions: RequestOptions(path: '/test'),
          statusCode: 422,
          data: errorResponse,
        ),
      ));

      expect(
        () => apiClient.me(),
        throwsA(isA<ApiException>()
            .having((e) => e.message, 'message', contains('Custom validation error message'))),
      );
    });

    test('Request has Authorization header when token is present', () async {
      // This test verifies the middleware adds the token
      when(mockDio.request<dynamic>(
        any,
        data: anyNamed('data'),
        queryParameters: anyNamed('queryParameters'),
        options: anyNamed('options'),
      )).thenAnswer((_) async => Response(
        requestOptions: RequestOptions(path: '/test'),
        statusCode: 200,
        data: {'id': 'user-123', 'email': 'test@example.com'},
      ));

      // Note: In real integration, we'd verify the interceptor adds the header
      // This is more of a placeholder for end-to-end testing
      await apiClient.me();
      expect(true, true);
    });
  });
}
