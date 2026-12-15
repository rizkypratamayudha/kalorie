import 'dart:io';

/// The camera scanner is supported on native Android/iOS only; desktop hosts
/// fall back to manual barcode entry.
bool isBarcodeCameraPlatformSupported() =>
    Platform.isAndroid || Platform.isIOS;
