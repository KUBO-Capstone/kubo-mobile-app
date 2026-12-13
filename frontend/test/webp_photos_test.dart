import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

// The server stores every uploaded photo as WebP (backend
// services/image-processing.ts: lossy, quality 80, alpha kept). These are
// 64x48 files made with exactly those settings; the app must be able to
// decode both kinds it gets.
void main() {
  Future<ui.Image> decode(String base64) async {
    final codec = await ui.instantiateImageCodec(base64Decode(base64));
    return (await codec.getNextFrame()).image;
  }

  test('an opaque WebP photo decodes', () async {
    final image = await decode(
      'UklGRkoAAABXRUJQVlA4ID4AAACQAwCdASpAADAAPm02mEkkIqKhIqgAgA2JZwB2AAAqNMY4fBmAAP7r3i//7FnLYF4//XlPiWWZfMsCAAAAAA==',
    );
    expect([image.width, image.height], [64, 48]);
  });

  test('a WebP with transparency (from a PNG) decodes', () async {
    final image = await decode(
      'UklGRnQAAABXRUJQVlA4WAoAAAAQAAAAPwAALwAAQUxQSBAAAAABB1DAiAgACeH/ejGi/6kfVlA4ID4AAACQAwCdASpAADAAPm02mEkkIqKhIqgAgA2JZwB2AAAqNMY4fBmAAP7r3i//7FnLYF4//XlPiWWZfMsCAAAAAA==',
    );
    expect([image.width, image.height], [64, 48]);
    final pixels = await image.toByteData();
    // Half transparent, as made.
    expect(pixels!.getUint8(3), inInclusiveRange(120, 135));
  });
}
