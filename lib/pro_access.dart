import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum StoreAccess { verified, absent, unavailable }

const _storeChannel = MethodChannel('membership_hub/pro_store');
const _smartChannel = MethodChannel('membership_hub/smart');
const widgetChoices = {'reminders', 'favorites', 'usage'};

Future<StoreAccess> readStoreAccess(bool restore) async {
  final answer = await _storeChannel.invokeMethod<String>(
    restore ? 'restore' : 'check',
  ).timeout(const Duration(seconds: 55));
  return switch (answer) {
    'verified' => StoreAccess.verified,
    'absent' => StoreAccess.absent,
    _ => StoreAccess.unavailable,
  };
}

class ProAccess extends ChangeNotifier with WidgetsBindingObserver {
  ProAccess({
    required this.prefs,
    required this.isStore,
    this.readStore = readStoreAccess,
    Future<void> Function(String)? updateWidget,
  }) : updateWidget = updateWidget ?? _updateWidget {
    _loadPreferences();
  }

  final SharedPreferences prefs;
  final bool isStore;
  final Future<StoreAccess> Function(bool restore) readStore;
  final Future<void> Function(String) updateWidget;
  bool preview = false;
  bool busy = false;
  bool _disposed = false;
  StoreAccess? storeResult;
  String widgetChoice = 'reminders';
  bool get enabled => isStore ? storeResult == StoreAccess.verified : preview;

  void _loadPreferences() {
    preview = !isStore && (prefs.getBool('pro_preview_v1') ?? false);
    final saved = prefs.getString('pro_widget_v1');
    widgetChoice = widgetChoices.contains(saved) ? saved! : 'reminders';
  }

  Future<void> reloadPreferences() async {
    _loadPreferences();
    await _syncWidget();
    if (!_disposed) notifyListeners();
  }

  static Future<void> _updateWidget(String choice) async {
    if (Platform.isAndroid) {
      final ok = await _smartChannel.invokeMethod<bool>('setWidgetShortcut', choice);
      if (ok != true) throw StateError('widget');
    }
  }

  Future<void> initialize() async {
    WidgetsBinding.instance.addObserver(this);
    await _syncWidget();
    if (!_disposed && isStore && prefs.getBool('pro_recheck_v1') == true) {
      await refresh(restore: false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isStore && !busy &&
        prefs.getBool('pro_recheck_v1') == true) {
      unawaited(refresh(restore: false));
    }
  }

  Future<void> _syncWidget() async {
    try {
      await updateWidget(enabled ? widgetChoice : 'reminders');
    } catch (_) {
      // Preferences remain available. Retry on the next launch or explicit edit.
    }
  }

  Future<void> setPreview(bool value) async {
    if (isStore || busy) return;
    busy = true;
    notifyListeners();
    try {
      if (!await prefs.setBool('pro_preview_v1', value)) throw StateError('storage');
      preview = value;
      await _syncWidget();
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refresh({required bool restore}) async {
    if (!isStore || busy || _disposed) return;
    busy = true;
    notifyListeners();
    try {
      storeResult = await readStore(restore);
      // This preference only requests a new verification. It never grants access.
      if (storeResult != StoreAccess.unavailable) {
        await prefs.setBool('pro_recheck_v1', storeResult == StoreAccess.verified);
      }
    } catch (_) {
      storeResult = StoreAccess.unavailable;
    } finally {
      await _syncWidget();
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> setWidgetChoice(String value) async {
    if (!enabled || busy || !widgetChoices.contains(value)) return;
    busy = true;
    notifyListeners();
    final previous = widgetChoice;
    try {
      await updateWidget(value);
      if (!await prefs.setString('pro_widget_v1', value)) throw StateError('storage');
      widgetChoice = value;
    } catch (_) {
      await updateWidget(previous);
      rethrow;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

class ProScope extends InheritedNotifier<ProAccess> {
  const ProScope({super.key, required ProAccess access, required super.child})
      : super(notifier: access);

  static ProAccess? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProScope>()?.notifier;
}
