import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/shared/data/api_request.dart';

// Every service relies on apiClient() for identity; if the header stops going
// out, every protected screen shows "Your session has expired".
void main() {
  test('apiClient sends the bearer token', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    String? seen;
    server.listen((request) {
      seen = request.headers.value('authorization');
      request.response
        ..statusCode = 200
        ..write('{}')
        ..close();
    });
    ApiSession.token = 'abc.def';
    final client = apiClient();
    await client.get(Uri.parse('http://127.0.0.1:${server.port}/x'));
    client.close();
    await server.close(force: true);
    expect(seen, 'Bearer abc.def');
  });

  // People using the app never see the developer's setup instructions; a
  // developer's own server (plain http) still gets them.
  test('the hosted server being unreachable reads as a user message', () {
    final hosted = unreachableMessageFor('https://kubo-mobile-app.onrender.com/api');
    expect(hosted, startsWith('Cannot connect to Kubo. Check your internet connection.'));
    expect(hosted, contains('starting up'));
    expect(hosted, isNot(contains('npm')));
    expect(hosted, isNot(contains('onrender.com')));

    final local = unreachableMessageFor('http://10.0.2.2:3000/api');
    expect(local, contains('http://10.0.2.2:3000/api'));
    expect(local, contains('npm run dev'));
  });
}
