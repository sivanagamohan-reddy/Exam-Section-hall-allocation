import 'dart:typed_data';

import 'file_downloader_stub.dart'
    if (dart.library.html) 'file_downloader_web.dart'
    if (dart.library.io) 'file_downloader_io.dart' as impl;

Future<bool> saveBytesAsFile({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) {
  return impl.saveBytesAsFile(
    bytes: bytes,
    filename: filename,
    mimeType: mimeType,
  );
}
