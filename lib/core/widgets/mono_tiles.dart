import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Turns the map black and white with a dark ground, like the rest of the
/// app: brightness is inverted and color dropped.
Widget monoTile(BuildContext context, Widget tile, TileImage image) =>
    ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        -0.20, -0.66, -0.07, 0, 236, //
        -0.20, -0.66, -0.07, 0, 236, //
        -0.20, -0.66, -0.07, 0, 236, //
        0, 0, 0, 1, 0,
      ]),
      child: tile,
    );
