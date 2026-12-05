import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

@JS('looInstallReady')
external JSBoolean get _looInstallReady;

@JS('looIsStandalone')
external JSBoolean _looIsStandalone();

@JS('looInstallApp')
external JSPromise<JSBoolean> _looInstallApp();

/// Chrome/Edge install prompt + standalone detection for the desk PWA.
class InstallAppService extends ChangeNotifier {
  InstallAppService() {
    if (!kIsWeb) return;
    _installed = _safeStandalone();
    _canInstall = !_installed && _safeReady();
    web.window.addEventListener('loo-install-ready', _onReady.toJS);
    web.window.addEventListener('loo-install-done', _onDone.toJS);
  }

  bool _canInstall = false;
  bool _installed = false;
  bool _busy = false;

  bool get canInstall => _canInstall;
  bool get installed => _installed;
  bool get busy => _busy;
  bool get showInstallAction => kIsWeb && !_installed;

  void _onReady(web.Event _) {
    _installed = _safeStandalone();
    _canInstall = !_installed && _safeReady();
    notifyListeners();
  }

  void _onDone(web.Event _) {
    _installed = true;
    _canInstall = false;
    _busy = false;
    notifyListeners();
  }

  bool _safeReady() {
    try {
      return _looInstallReady.toDart;
    } catch (_) {
      return false;
    }
  }

  bool _safeStandalone() {
    try {
      return _looIsStandalone().toDart;
    } catch (_) {
      return false;
    }
  }

  Future<InstallAppResult> install() async {
    if (!kIsWeb) return InstallAppResult.unsupported;
    if (_installed || _safeStandalone()) {
      _installed = true;
      _canInstall = false;
      notifyListeners();
      return InstallAppResult.alreadyInstalled;
    }
    if (!_safeReady()) {
      return InstallAppResult.manualNeeded;
    }
    _busy = true;
    notifyListeners();
    try {
      final accepted = (await _looInstallApp().toDart).toDart;
      _installed = accepted || _safeStandalone();
      _canInstall = !_installed && _safeReady();
      return accepted ? InstallAppResult.accepted : InstallAppResult.dismissed;
    } catch (_) {
      return InstallAppResult.manualNeeded;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}

enum InstallAppResult {
  accepted,
  dismissed,
  alreadyInstalled,
  manualNeeded,
  unsupported,
}
