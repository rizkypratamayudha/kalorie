import 'app_update_base.dart';

AppUpdateService createAppUpdateService() => _StubAppUpdateService();

class _StubAppUpdateService extends AppUpdateService {
  @override
  bool get updateAvailable => false;

  @override
  Future<void> applyUpdate() async {}
}
