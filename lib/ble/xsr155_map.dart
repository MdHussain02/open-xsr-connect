/// Built-in decoding map for the XSR155 (SCCU1 meter, CCUID prefix `0000`),
/// worked out from the bike logs of 2026-12-17. Yamaha's own mapping file is
/// not available, so each item notes how sure we are of it.
///
/// * rpm — group 0001 bytes 1–2. Confirmed: 0 with the engine off, about
///   1600 at idle, and it follows the throttle.
/// * speed — byte 3. NOT confirmed: the bike never moved in the logs, so it
///   was always 0.
/// * coolant / intake air — bytes 15 and 16. Coolant climbs with the engine
///   running; intake air climbs from heat soak after it stops. The −30
///   offset is an assumption (it could be −40): check against the meter.
/// * odometer — group 0048, 32 bits, 0.1 km. Confirmed: 4885.3 km matched the
///   bike's own meter.
/// * injection — CAN 023E, 16 bits. It follows the throttle; the 0.01 mL/s
///   scale is estimated from a normal idle consumption (about 0.3 L/h).
///
/// Also seen but not mapped, because the scale to degrees is unknown:
/// throttle, group 0001 byte 9 (0 = closed).
const xsr155MapJson = '''
{ "FormatVersion": 2,
  "DataGroup": {
    "LocalRecord": [
      {"ServiceID":"0x02000001","ItemName":"Engine speed","Unit":"rpm",
       "StartByte":"55","ID":"0001","Length":16,"IdBytePosition":2,
       "StartBit":0,"Format":"UI16"},
      {"ServiceID":"0x02000002","ItemName":"Vehicle speed (unconfirmed)",
       "Unit":"km/h","StartByte":"55","ID":"0001","Length":8,
       "IdBytePosition":3,"StartBit":0,"Format":"UI8"},
      {"ServiceID":"0x02000005","ItemName":"Coolant temperature","Unit":"C",
       "StartByte":"55","ID":"0001","Length":8,"IdBytePosition":15,
       "StartBit":0,"Format":"D","Offset":-30},
      {"ServiceID":"0x02000006","ItemName":"Intake air temperature",
       "Unit":"C","StartByte":"55","ID":"0001","Length":8,
       "IdBytePosition":16,"StartBit":0,"Format":"D","Offset":-30},
      {"ServiceID":"0x0200000A","ItemName":"Odometer","Unit":"km",
       "StartByte":"55","ID":"0048","Length":32,"IdBytePosition":4,
       "StartBit":0,"Format":"D","FactorTop":1,"FactorBottom":10}
    ],
    "CAN": [
      {"ServiceID":"0x0300000E","ItemName":"Fuel injection (estimated scale)",
       "Unit":"mL/s","StartByte":"56","ID":"023E","Length":16,
       "IdBytePosition":2,"StartBit":0,"Format":"D",
       "FactorTop":1,"FactorBottom":100}
    ] } }
''';
