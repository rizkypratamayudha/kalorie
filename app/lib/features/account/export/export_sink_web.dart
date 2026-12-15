import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'export_file.dart';

/// Web implementation: wraps the UTF-8 content of [file] in a [web.Blob],
/// points a temporary anchor at an object URL with `download=<file.name>` and
/// clicks it. The browser saves the file without navigating away from the PWA.
Future<bool> downloadExportFile(ExportFile file) async {
  final bytes = Uint8List.fromList(utf8.encode(file.content));
  final parts = <JSAny>[bytes.toJS].toJS;
  final blob = web.Blob(
    parts,
    web.BlobPropertyBag(type: '${file.mimeType};charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = file.name
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  // Revoke a moment later: Safari can cancel a download whose object URL is
  // revoked in the same task as the click.
  unawaited(
    Future<void>.delayed(
      const Duration(seconds: 1),
      () => web.URL.revokeObjectURL(url),
    ),
  );
  return true;
}
