import 'dart:typed_data' show Uint8List;

void downloadTextFile(String content, String filename) {
  throw UnsupportedError('File download is not available on this platform.');
}

void downloadBytesFile(
  Uint8List bytes,
  String filename, [
  String mimeType = 'application/octet-stream',
]) {
  throw UnsupportedError('File download is not available on this platform.');
}
