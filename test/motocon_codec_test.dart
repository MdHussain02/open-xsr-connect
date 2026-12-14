import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/motocon_codec.dart';
import 'package:moto_companion/ble/phone_slots.dart';
import 'package:moto_companion/phone/phone_events.dart';

String hex(List<int> b) =>
    b.map((e) => e.toRadixString(16).padLeft(2, '0')).join(' ').toUpperCase();

void main() {
  final t = DateTime(2026, 12, 14, 12, 34, 56);

  test('text field is 30 bytes UTF-16BE, 15 units, emoji dropped', () {
    final b = MotoConCodec.text30('Hi 👋 there, this is long');
    expect(b.length, 30);
    expect(b.sublist(0, 6), [0, 0x48, 0, 0x69, 0, 0x20]);
    expect(String.fromCharCodes([
      for (var i = 0; i < 30; i += 2) b[i] << 8 | b[i + 1]
    ]).replaceAll('\u0000', ''), 'Hi there, this ');
  });

  test('SCCU2 TelMessage matches the stock app example', () {
    final f = MotoConCodec.telMessage(
        seq: 2, title: 'Hi', text: 'Test', sender: 'Bob', counter: 0);
    expect(f.length, 172);
    expect(hex(f.sublist(0, 5)), '61 05 05 8C 1E');
    expect(hex(f.sublist(68, 76)), '05 8E 1F 02 00 48 00 69');
    expect(hex(f.sublist(170)), '00 B7');
    expect(MotoConCodec.checksumOk(f), isTrue);
  });

  test('SCCU2 Media with SNS flags and 80% battery', () {
    final f = MotoConCodec.media(
        now: t, battery: 80, all: 1, sns: 1, counter: 0);
    expect(f.length, 147);
    expect(hex(f.sublist(0, 13)), '62 07 05 8A 08 07 EA 0C 0E 0C 22 38 A0');
    expect(f[16], 0x05);
    expect(hex(f.sublist(145)), '00 3E');
    final plain = MotoConCodec.media(now: t, battery: 80, counter: 0);
    expect(plain.last, 0x43);
  });

  test('SCCU1 CAN frames', () {
    expect(hex(MotoConCodec.can058A(now: t, battery: 80, counter: 0)),
        'A6 01 05 8A 08 07 EA 0C 0E 0C 22 38 A0 00 B1');
    expect(hex(MotoConCodec.can058B(all: 1, counter: 1)),
        'A6 01 05 8B 02 04 00 01 C2');
  });

  test('generation from advertised name', () {
    expect(MotoConCodec.generationOf(
        MotoConCodec.ccuidFromName('YCCU_00080123456789')), CcuGeneration.sccu2);
    expect(MotoConCodec.ccuidFromName('XSR155 Simulator'), isNull);
  });

  test('state machine: flags read once, text sent in two frames, seq bumps',
      () {
    final s = MeterPhoneState(CcuGeneration.sccu2);
    s.set(PhoneSlots.notification(
        category: NotifCategory.sns,
        posted: true,
        title: 'WhatsApp',
        body: 'On my way',
        sender: 'Asha'));
    final t1 = s.nextTelMessage(), t2 = s.nextTelMessage(), t3 = s.nextTelMessage();
    expect(t1[71], 2); // seq
    expect(t1.sublist(72, 74), [0, 0x57]); // 'W'
    expect(t2.sublist(72, 74), [0, 0x57]);
    expect(t3.sublist(72, 102).every((b) => b == 0), isTrue);
    expect(t2[170], 1); // counter advances
    final m1 = s.nextMedia(t), m2 = s.nextMedia(t);
    expect(m1[16], 0x05);
    expect(m2[16], 0x00); // cleared after one read
  });
}
