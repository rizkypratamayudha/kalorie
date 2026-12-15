import 'install_service_base.dart';

InstallService createInstallService() => _StubInstallService();

class _StubInstallService extends InstallService {
  @override
  bool get canInstall => false;

  @override
  bool get isIOS => false;

  @override
  bool get isStandalone => false;

  @override
  Future<InstallPromptOutcome> promptInstall() async {
    return InstallPromptOutcome.unavailable;
  }
}
