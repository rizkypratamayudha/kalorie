export 'barcode_platform_stub.dart'
    if (dart.library.io) 'barcode_platform_io.dart'
    if (dart.library.js_interop) 'barcode_platform_web.dart';
