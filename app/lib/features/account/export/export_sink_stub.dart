import 'export_file.dart';

/// Non-web fallback: file export is only implemented for the web PWA. Returns
/// `false` so the caller reports a graceful failure instead of throwing.
Future<bool> downloadExportFile(ExportFile file) async => false;
