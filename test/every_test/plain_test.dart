import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The config is for every file in the folder, so for files like this one too.
void main() {
  test('a test with no widgets can still use the web', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => request.response.close());
    final client = HttpClient();
    final request = await client.get('127.0.0.1', server.port, '/');
    expect((await request.close()).statusCode, 200);
    client.close();
    await server.close();
  });

  testWidgets('a widget test can not', (tester) async {
    final client = HttpClient();
    final request = await client.getUrl(Uri.parse('http://127.0.0.1/'));
    expect((await request.close()).statusCode, 400);
    client.close();
  });
}
