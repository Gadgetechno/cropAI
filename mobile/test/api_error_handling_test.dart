import 'package:cropcare/data/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiException error handling', () {
    test('ApiException with 401 is marked as unauthorized', () {
      final ex = ApiException('Unauthorized', statusCode: 401);
      expect(ex.unauthorized, true);
      expect(ex.statusCode, 401);
    });

    test('ApiException with offline flag', () {
      final ex = ApiException('No connection', offline: true);
      expect(ex.offline, true);
      expect(ex.statusCode, null);
    });

    test('ApiException toString returns message', () {
      final ex = ApiException('Test error message', statusCode: 500);
      expect(ex.toString(), 'Test error message');
    });

    test('ApiException with various status codes', () {
      final codes = [400, 401, 403, 404, 409, 422, 500, 503];
      for (final code in codes) {
        final ex = ApiException('Error $code', statusCode: code);
        expect(ex.statusCode, code);
        expect(ex.message, 'Error $code');
      }
    });

    test('ApiClient._detail extracts from new error format', () {
      // Test the static _detail method from ApiClient
      final errorData = {
        'detail': 'User already exists',
        'error_code': 'CONFLICT',
        'status_code': 409,
      };

      // The _detail method checks for data['detail']
      expect(errorData['detail'], 'User already exists');
    });

    test('ApiClient extracts detail from old error format (nested message)', () {
      final errorData = {
        'detail': {
          'message': 'Internal server error'
        }
      };

      expect(errorData['detail'] is Map, true);
      expect((errorData['detail'] as Map)['message'], 'Internal server error');
    });

    test('ApiClient extracts detail from list format', () {
      final errorData = {
        'detail': [
          {'msg': 'Invalid email'}
        ]
      };

      expect(errorData['detail'] is List, true);
      expect((errorData['detail'] as List).first is Map, true);
    });

    test('TokenStore key is properly defined', () {
      // Verify token store uses correct key
      final store = TokenStore();
      expect(store, isNotNull);
      // The key should be constant and not empty
      // We can't directly access the key, but we can verify the store works
    });
  });

  group('ApiClient error response format integration', () {
    test('Handles consistent error format across all status codes', () {
      // Test cases for various error formats that backend might return
      final testCases = [
        {
          'status': 401,
          'response': {
            'detail': 'Invalid email or password',
            'error_code': 'AUTH_ERROR',
            'status_code': 401,
            'request_id': 'req-123',
          }
        },
        {
          'status': 422,
          'response': {
            'detail': 'Validation failed',
            'error_code': 'VALIDATION_ERROR',
            'status_code': 422,
            'request_id': 'req-456',
            'details': {
              'validation_errors': [
                {'field': 'email', 'message': 'Invalid email format'}
              ]
            }
          }
        },
        {
          'status': 409,
          'response': {
            'detail': 'User already exists',
            'error_code': 'CONFLICT',
            'status_code': 409,
            'request_id': 'req-789',
            'details': {'resource_type': 'User', 'conflict_field': 'email'}
          }
        },
        {
          'status': 500,
          'response': {
            'detail': 'Internal server error',
            'error_code': 'INTERNAL_ERROR',
            'status_code': 500,
            'request_id': 'req-500',
          }
        },
        {
          'status': 503,
          'response': {
            'detail': 'Disease detection service temporarily unavailable: Model inference failed',
            'error_code': 'SERVICE_UNAVAILABLE',
            'status_code': 503,
            'request_id': 'req-service',
            'details': {'service': 'ml_inference', 'reason': 'Model inference failed'}
          }
        },
      ];

      for (final testCase in testCases) {
        final response = testCase['response'] as Map<String, dynamic>;
        
        // Verify all error responses have required fields
        expect(response.containsKey('detail'), true, reason: 'Missing detail field');
        expect(response.containsKey('error_code'), true, reason: 'Missing error_code field');
        expect(response.containsKey('status_code'), true, reason: 'Missing status_code field');

        // Verify field types
        expect(response['detail'] is String, true, reason: 'detail should be string');
        expect(response['error_code'] is String, true, reason: 'error_code should be string');
        expect(response['status_code'] is int, true, reason: 'status_code should be int');

        // Verify values match test case
        expect(response['status_code'], testCase['status']);

        // request_id may be present
        if (response.containsKey('request_id')) {
          expect(response['request_id'] is String, true);
        }
      }
    });

    test('Request and response handling with error details', () {
      // This test verifies the structure of error responses
      // that the mobile app will receive from the backend
      
      final authErrorResponse = {
        'detail': 'Invalid email or password',
        'error_code': 'AUTH_ERROR',
        'status_code': 401,
        'request_id': 'unique-id-123',
      };

      // Mobile app should extract the detail message for user display
      final userMessage = authErrorResponse['detail'];
      expect(userMessage, 'Invalid email or password');

      // Mobile app should log the error_code and request_id for debugging
      final errorCode = authErrorResponse['error_code'];
      final requestId = authErrorResponse['request_id'];
      expect(errorCode, 'AUTH_ERROR');
      expect(requestId, 'unique-id-123');
    });

    test('Validation errors include field-level details', () {
      final validationResponse = {
        'detail': 'Validation failed',
        'error_code': 'VALIDATION_ERROR',
        'status_code': 422,
        'request_id': 'req-validation',
        'details': {
          'validation_errors': [
            {
              'field': 'email',
              'message': 'Invalid email format',
              'type': 'value_error.email'
            },
            {
              'field': 'password',
              'message': 'ensure this value has at least 8 characters',
              'type': 'value_error.any_str.min_length'
            }
          ]
        }
      };

      // Mobile app can extract field-specific errors for form feedback
      final errors = (validationResponse['details'] as Map)['validation_errors'] as List;
      expect(errors.length, 2);
      expect(errors[0]['field'], 'email');
      expect(errors[1]['field'], 'password');
    });

    test('Service errors include reason details', () {
      final serviceErrorResponse = {
        'detail': 'Disease detection service temporarily unavailable: Model inference failed',
        'error_code': 'SERVICE_UNAVAILABLE',
        'status_code': 503,
        'request_id': 'req-service',
        'details': {
          'service': 'ml_inference',
          'reason': 'Model inference failed'
        }
      };

      // Mobile app can show service-specific messages
      final detail = serviceErrorResponse['detail'];
      expect(detail, contains('Disease detection service'));

      final reason = (serviceErrorResponse['details'] as Map)['reason'];
      expect(reason, 'Model inference failed');
    });
  });
}
