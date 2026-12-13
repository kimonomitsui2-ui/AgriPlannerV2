// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:convert';
import 'dart:html' show Blob, AnchorElement, Url;
import 'dart:typed_data' show Uint8List;

void downloadTextFile(String content, String filename) {
  final bytes = utf8.encode(content);
  downloadBytesFile(
    Uint8List.fromList(bytes),
    filename,
    'text/csv;charset=utf-8',
  );
}

void downloadBytesFile(
  Uint8List bytes,
  String filename, [
  String mimeType = 'application/octet-stream',
]) {
  final blob = Blob([bytes], mimeType);
  final url = Url.createObjectUrlFromBlob(blob);
  final anchor = AnchorElement(href: url)
    ..download = filename
    ..click();
  anchor.remove();
  Url.revokeObjectUrl(url);
}
