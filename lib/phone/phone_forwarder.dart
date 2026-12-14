import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ble/phone_slots.dart';
import '../ble/telemetry.dart';
import '../ble/vehicle_link.dart';
import '../state/providers.dart';
import 'phone_events.dart';

/// User choices for what reaches the meter.
@immutable
class ForwardSettings {
  const ForwardSettings({
    this.notifications = false,
    this.calls = false,
    this.sns = true,
    this.email = true,
    this.other = false,
    this.phoneStatus = true,
    this.mutedApps = const {},
  });

  final bool notifications;
  final bool calls;
  final bool sns;
  final bool email;
  final bool other;

  /// Phone battery, signal and clock.
  final bool phoneStatus;

  /// Package names never forwarded.
  final Set<String> mutedApps;

  bool allows(NotifCategory c) => switch (c) {
        NotifCategory.sns => sns,
        NotifCategory.email => email,
        NotifCategory.other => other,
      };

  ForwardSettings copyWith({
    bool? notifications,
    bool? calls,
    bool? sns,
    bool? email,
    bool? other,
    bool? phoneStatus,
    Set<String>? mutedApps,
  }) =>
      ForwardSettings(
        notifications: notifications ?? this.notifications,
        calls: calls ?? this.calls,
        sns: sns ?? this.sns,
        email: email ?? this.email,
        other: other ?? this.other,
        phoneStatus: phoneStatus ?? this.phoneStatus,
        mutedApps: mutedApps ?? this.mutedApps,
      );

  Map<String, Object> toJson() => {
        'notifications': notifications,
        'calls': calls,
        'sns': sns,
        'email': email,
        'other': other,
        'phoneStatus': phoneStatus,
        'mutedApps': mutedApps.toList(),
      };

  factory ForwardSettings.fromJson(Map<String, Object?> j) => ForwardSettings(
        notifications: j['notifications'] as bool? ?? false,
        calls: j['calls'] as bool? ?? false,
        sns: j['sns'] as bool? ?? true,
        email: j['email'] as bool? ?? true,
        other: j['other'] as bool? ?? false,
        phoneStatus: j['phoneStatus'] as bool? ?? true,
        mutedApps: ((j['mutedApps'] as List?) ?? const []).cast<String>().toSet(),
      );
}

/// Something that was (or would be) shown on the meter, for the in-app log.
@immutable
class ForwardedItem {
  const ForwardedItem({
    required this.at,
    required this.icon,
    required this.title,
    required this.text,
    required this.delivered,
    this.packageName,
  });
  final DateTime at;
  final String icon; // 'call' | 'missed' | 'sns' | 'email' | 'other'
  final String title;
  final String text;
  final bool delivered; // false = bike wasn't connected
  final String? packageName;
}

@immutable
class ForwarderState {
  const ForwarderState({
    this.settings = const ForwardSettings(),
    this.listenerEnabled = false,
    this.callPermission = false,
    this.recent = const [],
  });
  final ForwardSettings settings;
  final bool listenerEnabled;
  final bool callPermission;
  final List<ForwardedItem> recent;

  ForwarderState copyWith({
    ForwardSettings? settings,
    bool? listenerEnabled,
    bool? callPermission,
    List<ForwardedItem>? recent,
  }) =>
      ForwarderState(
        settings: settings ?? this.settings,
        listenerEnabled: listenerEnabled ?? this.listenerEnabled,
        callPermission: callPermission ?? this.callPermission,
        recent: recent ?? this.recent,
      );
}

/// Turns phone events into the stock app's "data slot" updates
/// (see [PhoneSlots]) and pushes them to the connected bike.
class PhoneForwarder extends StateNotifier<ForwarderState> {
  PhoneForwarder(this._ref, {PhoneEvents? events})
      : _events = events ?? PhoneEvents.instance,
        super(const ForwarderState()) {
    _init();
  }

  final Ref _ref;
  final PhoneEvents _events;
  StreamSubscription<Object>? _sub;
  Timer? _statusTimer;
  CallState _call = CallState.idle;
  final Map<String, DateTime> _recentKeys = {};

  static const _prefsKey = 'forward_settings_v1';

  VehicleLink get _link => _ref.read(vehicleLinkProvider);
  bool get _connected => _link.currentStatus == LinkStatus.connected;

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null) {
        state = state.copyWith(
          settings: ForwardSettings.fromJson(
            (jsonDecode(raw) as Map).cast<String, Object?>(),
          ),
        );
      }
    } catch (_) {}
    await refreshPermissions();
    _sub = _events.events.listen(_onEvent);
    _statusTimer =
        Timer.periodic(const Duration(seconds: 30), (_) => pushPhoneStatus());
    // Fresh connection → send clock/battery/signal straight away.
    _ref.listen(linkStatusProvider, (_, next) {
      if (next.value == LinkStatus.connected) pushPhoneStatus();
    });
  }

  Future<void> refreshPermissions() async {
    final listener = await _events.isListenerEnabled();
    final calls =
        state.settings.calls ? await _events.startCallWatch() : false;
    if (mounted) {
      state = state.copyWith(listenerEnabled: listener, callPermission: calls);
    }
  }

  Future<void> update(ForwardSettings s) async {
    state = state.copyWith(settings: s);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(s.toJson()));
    if (s.calls) {
      final ok = await _events.startCallWatch();
      if (mounted) state = state.copyWith(callPermission: ok);
    } else {
      await _events.stopCallWatch();
    }
  }

  void _log(ForwardedItem item) {
    final list = [item, ...state.recent];
    state = state.copyWith(recent: list.take(30).toList());
  }

  Future<bool> _push(Map<String, List<int>> slots) async {
    if (!_connected) return false;
    await _link.setPhoneSlots(slots);
    return true;
  }

  void _onEvent(Object e) {
    if (e is PhoneNotification) _onNotification(e);
    if (e is PhoneCall) _onCall(e);
  }

  Future<void> _onNotification(PhoneNotification n) async {
    final s = state.settings;
    if (!s.notifications || !s.allows(n.category)) return;
    if (s.mutedApps.contains(n.packageName)) return;

    if (n.posted) {
      // Chat apps re-post the same notification on every update; only
      // forward each distinct message once.
      final sig = '${n.key}|${n.sender}|${n.body}';
      final now = DateTime.now();
      _recentKeys.removeWhere((_, t) => now.difference(t).inMinutes > 5);
      if (_recentKeys.containsKey(sig)) return;
      _recentKeys[sig] = now;
    }

    final ok = await _push(PhoneSlots.notification(
      category: n.category,
      posted: n.posted,
      title: n.app,
      body: n.body,
      sender: n.sender,
    ));
    if (n.posted) {
      _log(ForwardedItem(
        at: n.time,
        icon: n.category.name,
        title: n.sender.isEmpty ? n.app : '${n.sender} · ${n.app}',
        text: n.body,
        delivered: ok,
        packageName: n.packageName,
      ));
    }
  }

  Future<void> _onCall(PhoneCall c) async {
    if (!state.settings.calls) return;
    final prev = _call;
    _call = c.state;
    final slots = PhoneSlots.call(prev: prev, next: c.state, caller: c.caller);
    if (slots == null) return;
    final ok = await _push(slots);
    if (c.state == CallState.ringing || c.missed) {
      _log(ForwardedItem(
        at: DateTime.now(),
        icon: c.missed ? 'missed' : 'call',
        title: c.caller.isEmpty ? 'Unknown caller' : c.caller,
        text: c.missed ? 'Missed call' : 'Incoming call',
        delivered: ok,
      ));
    }
  }

  /// Phone battery, signal bars and the clock.
  Future<void> pushPhoneStatus() async {
    if (!state.settings.phoneStatus || !_connected) return;
    final battery = await _events.batteryPercent();
    final signal = await _events.signalLevel();
    await _push(PhoneSlots.status(
      batteryPercent: battery,
      signalBars: signal,
    ));
  }

  /// Sends a sample message so the user can check what the meter shows.
  Future<void> sendTest() async {
    final ok = await _push(PhoneSlots.notification(
      category: NotifCategory.sns,
      posted: true,
      title: 'XSR Connect',
      body: 'Test message - ride safe!',
      sender: 'XSR Connect',
    ));
    _log(ForwardedItem(
      at: DateTime.now(),
      icon: 'sns',
      title: 'XSR Connect',
      text: 'Test message - ride safe!',
      delivered: ok,
    ));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _statusTimer?.cancel();
    super.dispose();
  }
}

final phoneForwarderProvider =
    StateNotifierProvider<PhoneForwarder, ForwarderState>(
  (ref) => PhoneForwarder(ref),
);
