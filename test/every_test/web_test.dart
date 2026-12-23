import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => HttpOverrides.global = null);

  testWidgets('a test that turned the web on keeps it', (tester) async {
    await tester.runAsync(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) => request.response.close());
      final client = HttpClient();
      final request = await client.get('127.0.0.1', server.port, '/');
      expect((await request.close()).statusCode, 200);
      client.close();
      await server.close();
    });
  });
}
