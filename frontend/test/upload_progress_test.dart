import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/chat/widgets/chat_input_bar.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Uploads say how far along they are: the request counts its bytes as they
// go, and the chat shows "Sending video… 45%" over the message field.

void main() {
  test('an upload reports its progress from 0 up to 1, in order', () async {
    final dir = await Directory.systemTemp.createTemp('kubo_upload_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/clip.mp4')..writeAsBytesSync(List<int>.filled(300 * 1024, 7));

    final request = http.MultipartRequest('POST', Uri.parse('https://api.test/upload'));
    request.files.add(await http.MultipartFile.fromPath('photos', file.path));
    final seen = <double>[];
    var received = 0;
    String? contentType;
    final client = MockClient.streaming((sent, body) async {
      contentType = sent.headers['content-type'];
      await for (final chunk in body) {
        received += chunk.length;
      }
      return http.StreamedResponse(Stream.value([]), 200);
    });

    await client.send(withUploadProgress(request, seen.add));

    expect(seen.first, 0);
    expect(seen.last, 1);
    expect(seen.length, greaterThan(2), reason: 'a 300 KB body goes up in several chunks');
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i], greaterThanOrEqualTo(seen[i - 1]));
    }
    // The body and its multipart type arrive as they would without it.
    expect(received, request.contentLength);
    expect(contentType, startsWith('multipart/form-data; boundary='));
  });

  testWidgets('the chat shows how much of a video has gone up', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChatInputBar(
          controller: TextEditingController(),
          onSend: () {},
          sending: false,
          onAttachPhoto: () {},
          sendingPhoto: true,
          uploadProgress: 0.45,
          uploadingVideo: true,
        ),
      ),
    ));

    expect(find.text('Sending video… 45%'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 0.45);
  });
}
