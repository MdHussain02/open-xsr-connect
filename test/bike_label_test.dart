import 'package:flutter_test/flutter_test.dart';
import 'package:moto_companion/ble/bike_label.dart';
import 'package:moto_companion/ble/motocon_codec.dart';

void main() {
  test('bare bike id', () {
    final l = BikeLabel.parse('00080123ABCD99');
    expect(l.ccuid, '00080123ABCD99');
    expect(l.generation, CcuGeneration.sccu2);
    expect(l.passKey, isNull);
  });

  test('advertised name', () {
    expect(BikeLabel.parse('YCCU_00000123456789').ccuid, '00000123456789');
  });

  test('id and key joined by a separator', () {
    final l = BikeLabel.parse('00200123456789,aB3x9Q');
    expect(l.ccuid, '00200123456789');
    expect(l.passKey, 'aB3x9Q');
  });

  test('labelled values', () {
    final l = BikeLabel.parse(
        'CCUID:00080123456789;PASSKEY:123456;VIN:MH3RG4610PK012345');
    expect(l.ccuid, '00080123456789');
    expect(l.passKey, '123456');
    expect(l.vin, 'MH3RG4610PK012345');
  });

  test('frame number only', () {
    final l = BikeLabel.parse('MH3RG4610PK012345');
    expect(l.vin, 'MH3RG4610PK012345');
    expect(l.ccuid, isNull);
    expect(l.passKey, isNull);
  });

  test('six characters alone are a key', () {
    expect(BikeLabel.parse('482913').passKey, '482913');
  });

  test('unrelated code finds nothing, shape hides content', () {
    final l = BikeLabel.parse('https://example.com/manual');
    expect(l.isEmpty, isTrue);
    expect(l.shape, isNot(contains('example')));
  });
}
