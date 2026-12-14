import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Matches the stock app's McAppCategory.
enum NotifCategory { sns, email, other }

enum CallState { idle, ringing, active }

/// A phone notification captured by the Android listener service.
@immutable
class PhoneNotification {
  const PhoneNotification({
    required this.posted,
    required this.category,
    required this.packageName,
    required this.app,
    required this.sender,
    required this.body,
    required this.key,
    required this.time,
  });

  final bool posted; // false = removed / dismissed
  final NotifCategory category;
  final String packageName;
  final String app;
  final String sender;
  final String body;
  final String key;
  final DateTime time;

  factory PhoneNotification.fromMap(Map<Object?, Object?> m) =>
      PhoneNotification(
        posted: m['type'] == 'posted',
        category: switch (m['category']) {
          'sns' => NotifCategory.sns,
          'email' => NotifCategory.email,
          _ => NotifCategory.other,
        },
        packageName: (m['package'] as String?) ?? '',
        app: (m['app'] as String?) ?? '',
        sender: (m['sender'] as String?) ?? '',
        body: (m['body'] as String?) ?? '',
        key: (m['key'] as String?) ?? '',
        time: DateTime.fromMillisecondsSinceEpoch(
          (m['time'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
}

@immutable
class PhoneCall {
  const PhoneCall({
    required this.state,
    required this.missed,
    required this.caller,
  });
  final CallState state;
  final bool missed;
  final String caller;

  factory PhoneCall.fromMap(Map<Object?, Object?> m) => PhoneCall(
        state: switch (m['state']) {
          'ringing' => CallState.ringing,
          'active' => CallState.active,
          _ => CallState.idle,
        },
        missed: m['missed'] == true,
        caller: (m['caller'] as String?) ?? '',
      );
}

/// Platform side of phone forwarding. Android only: iOS doesn't let apps read
/// other apps' notifications (the bike would use ANCS there instead).
class PhoneEvents {
  PhoneEvents._();
  static final instance = PhoneEvents._();

  static const _methods = MethodChannel('xsr/phone');
  static const _events = EventChannel('xsr/phone_events');

  bool get supported => defaultTargetPlatform == TargetPlatform.android;

  Stream<Object>? _stream;

  /// Notification and call events, as [PhoneNotification] / [PhoneCall].
  Stream<Object> get events {
    if (!supported) return const Stream.empty();
    return _stream ??= _events
        .receiveBroadcastStream()
        .map<Object?>((e) {
          final m = e as Map<Object?, Object?>;
          return switch (m['kind']) {
            'notification' => PhoneNotification.fromMap(m),
            'call' => PhoneCall.fromMap(m),
            _ => null,
          };
        })
        .where((e) => e != null)
        .cast<Object>()
        .asBroadcastStream();
  }

  Future<bool> isListenerEnabled() async =>
      supported &&
      (await _methods.invokeMethod<bool>('isListenerEnabled') ?? false);

  Future<void> openListenerSettings() =>
      _methods.invokeMethod('openListenerSettings');

  /// Starts call-state tracking; returns false without READ_PHONE_STATE.
  Future<bool> startCallWatch() async =>
      supported && (await _methods.invokeMethod<bool>('startCallWatch') ?? false);

  Future<void> stopCallWatch() async {
    if (supported) await _methods.invokeMethod('stopCallWatch');
  }

  Future<int?> batteryPercent() async =>
      supported ? _methods.invokeMethod<int>('batteryPercent') : null;

  /// 0..4 bars, or null when unknown.
  Future<int?> signalLevel() async {
    if (!supported) return null;
    final v = await _methods.invokeMethod<int>('signalLevel');
    return (v == null || v < 0) ? null : v;
  }
}
