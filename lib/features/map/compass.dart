import 'package:flutter/services.dart';

/// The direction the phone points, in degrees clockwise from north. Ends or
/// fails quietly on a phone without a compass.
Stream<double> compassHeadings() =>
    const EventChannel('xsr/compass')
        .receiveBroadcastStream()
        .map((d) => (d as num).toDouble());

/// The shortest way to turn from one direction to another, -180..180.
double turnBetween(double from, double to) =>
    ((to - from + 540) % 360 + 360) % 360 - 180;
