import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'online_listener_base.dart';

OnlineSubscription watchOnline(OnlineCallback onOnline) {
  return _WebOnlineSubscription(onOnline);
}

class _WebOnlineSubscription implements OnlineSubscription {
  _WebOnlineSubscription(OnlineCallback onOnline) {
    _handler = ((web.Event event) {
      onOnline();
    }).toJS;
    web.window.addEventListener('online', _handler);
  }

  late final JSFunction _handler;

  @override
  void dispose() {
    web.window.removeEventListener('online', _handler);
  }
}
