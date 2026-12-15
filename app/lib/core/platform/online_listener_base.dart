typedef OnlineCallback = void Function();

/// Handle for a registered browser `online` listener.
abstract interface class OnlineSubscription {
  void dispose();
}
