import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nipino_manabu/services/api_error.dart';

void main() {
  group('describeApiError', () {
    test('distinguishes transport failures from unusable responses', () {
      // Every API method used to answer "Network error" for both cases, which
      // told the user to check a connection that was working fine.
      expect(describeApiError(const SocketException('no route')),
          contains('connection'));
      expect(describeApiError(TimeoutException('slow')), contains('connection'));
      expect(describeApiError(const FormatException('<html>500</html>')),
          contains('Unexpected response'));
      expect(describeApiError(StateError('bad state')),
          'Something went wrong. Please try again.');
    });
  });

  group('decodeJsonBody', () {
    test('returns an empty map for an HTML error page instead of throwing', () {
      final body = decodeJsonBody(
          'test', http.Response('<html><body>502</body></html>', 502));
      expect(body, isEmpty);
    });

    test('returns an empty map for an empty body', () {
      expect(decodeJsonBody('test', http.Response('', 204)), isEmpty);
    });

    test('decodes a JSON object body', () {
      final body = decodeJsonBody(
          'test', http.Response('{"success":true,"coins":10}', 200));
      expect(body['success'], isTrue);
      expect(body['coins'], 10);
    });
  });

  group('httpErrorMessage', () {
    test('prefers the message the server sent', () {
      expect(httpErrorMessage({'message': 'Not enough coins.'}, 402),
          'Not enough coins.');
    });

    test('falls back to the status code when there is no message', () {
      // A 5xx with an unparseable body left `error` null, so screens showed
      // nothing at all.
      expect(httpErrorMessage(const {}, 502), contains('502'));
      expect(httpErrorMessage(const {'message': ''}, 422), contains('422'));
    });
  });

  group('isTransportError', () {
    test('covers the exceptions package:http throws', () {
      expect(isTransportError(http.ClientException('dropped')), isTrue);
      expect(isTransportError(const FormatException('bad json')), isFalse);
    });
  });
}
