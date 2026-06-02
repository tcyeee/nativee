import 'package:flutter/foundation.dart';
import 'app_settings.dart';
import 'settings_store.dart';

/// 持有当前 AppSettings,变更时通知监听者;持久化由 persist() 显式触发。
class SettingsController extends ChangeNotifier {
  final SettingsStore _store;
  AppSettings _value;

  SettingsController(this._store, {AppSettings initial = const AppSettings()}) : _value = initial;

  AppSettings get value => _value;

  /// 启动时从磁盘载入。
  Future<void> load() async {
    _value = await _store.load();
    notifyListeners();
  }

  /// 更新内存值并通知(不写盘)。
  void update(AppSettings next) {
    if (next == _value) return;
    _value = next;
    notifyListeners();
  }

  /// 写盘(设置页返回时调用)。
  Future<void> persist() => _store.save(_value);
}
