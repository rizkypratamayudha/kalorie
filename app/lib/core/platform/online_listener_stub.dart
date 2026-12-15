import 'online_listener_base.dart';

OnlineSubscription watchOnline(OnlineCallback onOnline) {
  return const _NoopOnlineSubscription();
}

class _NoopOnlineSubscription implements OnlineSubscription {
  const _NoopOnlineSubscription();

  @override
  void dispose() {}
}
