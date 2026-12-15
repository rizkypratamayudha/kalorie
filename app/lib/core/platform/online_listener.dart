import 'online_listener_base.dart';
import 'online_listener_stub.dart'
    if (dart.library.js_interop) 'online_listener_web.dart'
    as platform;

export 'online_listener_base.dart';

/// Listens for the browser's `online` event on the web; a no-op elsewhere.
OnlineSubscription watchOnline(OnlineCallback onOnline) =>
    platform.watchOnline(onOnline);
