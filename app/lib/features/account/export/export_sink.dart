import 'export_file.dart';
import 'export_sink_stub.dart'
    if (dart.library.js_interop) 'export_sink_web.dart' as platform;

/// Hands [file] to the platform download mechanism.
///
/// On the web this triggers a Blob download and returns `true`. On every other
/// platform (VM, native) it returns `false` without throwing so callers can
/// show a graceful "not supported" message instead of crashing.
Future<bool> downloadExportFile(ExportFile file) =>
    platform.downloadExportFile(file);
