import 'dart:convert';

import '../phone/phone_events.dart';

/// The stock app keeps phone state in a key → bytes "data slot" store
/// (`CoreDataCollection`), which the vehicle link reads when it builds its
/// periodic messages. These helpers produce exactly the slot updates the stock
/// app makes for each phone event (MotoCon SDK `j2` handlers), so the wire
/// encoder can stay a straight port.
class PhoneSlots {
  PhoneSlots._();

  // Slot keys (i2 enums in the SDK).
  static const incomingCall = 'INCOMING_CALL';
  static const missedCall = 'MISSED_CALL';
  static const activeCall = 'ACTIVE_CALL';
  static const phoneNumber = 'PHONE_NUMBER';
  static const caller = 'CALLER';
  static const allNotification = 'ALL_NOTIFICATION';
  static const snsNotification = 'SNS_NOTIFICATION';
  static const emailNotification = 'EMAIL_NOTIFICATION';
  static const newMessageFlag = 'NEW_MESSAGE_FLAG';
  static const title = 'TITLE';
  static const body = 'BODY';
  static const sender = 'SENDER';
  static const phoneBattery = 'PHONE_BATTERY';
  static const signalStrength = 'SIGNAL_STRENGTH';

  /// Slots the SDK zeroes after they've been read once (event flags).
  static const clearOnRead = {
    incomingCall, missedCall, activeCall,
    snsNotification, emailNotification, allNotification,
    newMessageFlag, title, body, sender,
  };

  /// Notification posted (1) or removed (2), per McAppCategory.
  static Map<String, List<int>> notification({
    required NotifCategory category,
    required bool posted,
    required String title,
    required String body,
    required String sender,
  }) {
    var sns = 0, email = 0, all = 0;
    switch (category) {
      case NotifCategory.sns:
        if (posted) {
          sns = 1;
          all = 1;
        } else {
          sns = 2;
        }
      case NotifCategory.email:
        if (posted) {
          email = 1;
          all = 1;
        } else {
          email = 2;
        }
      case NotifCategory.other:
        all = posted ? 1 : 2;
    }
    return {
      snsNotification: [sns],
      emailNotification: [email],
      allNotification: [all],
      newMessageFlag: [1],
      PhoneSlots.title: utf8.encode(title),
      PhoneSlots.body: utf8.encode(body),
      PhoneSlots.sender: utf8.encode(sender),
    };
  }

  /// Call-state transition, or null when the SDK sends nothing for it.
  static Map<String, List<int>>? call({
    required CallState prev,
    required CallState next,
    required String caller,
  }) {
    if (prev == CallState.idle && next == CallState.ringing) {
      return {
        incomingCall: [1],
        missedCall: [0],
        activeCall: [0],
        PhoneSlots.caller: utf8.encode(caller),
      };
    }
    if (prev == CallState.ringing && next == CallState.idle) {
      return {
        incomingCall: [2],
        missedCall: [1],
        activeCall: [0],
        phoneNumber: const [],
        PhoneSlots.caller: const [],
      };
    }
    if (prev == CallState.ringing && next == CallState.active) {
      return {incomingCall: [2], missedCall: [0], activeCall: [1]};
    }
    if (prev == CallState.active && next == CallState.idle) {
      return {
        incomingCall: [0],
        missedCall: [0],
        activeCall: [2],
        phoneNumber: const [],
        PhoneSlots.caller: const [],
      };
    }
    return null;
  }

  /// Phone battery % and signal bars (the clock is added when encoding).
  static Map<String, List<int>> status({int? batteryPercent, int? signalBars}) =>
      {
        if (batteryPercent != null)
          phoneBattery: [batteryPercent.clamp(0, 100)],
        if (signalBars != null) signalStrength: [signalBars.clamp(0, 4)],
      };
}
