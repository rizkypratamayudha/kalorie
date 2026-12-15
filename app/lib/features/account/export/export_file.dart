/// A single generated export file, ready to be handed to the platform sink.
class ExportFile {
  const ExportFile({
    required this.name,
    required this.content,
    required this.mimeType,
  });

  /// Suggested download file name, e.g. `kaloriku-export-2026-12-15.json`.
  final String name;

  /// UTF-8 text content of the file.
  final String content;

  /// MIME type: `application/json` or `text/csv`.
  final String mimeType;
}
