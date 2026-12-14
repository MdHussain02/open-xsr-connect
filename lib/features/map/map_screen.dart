import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_colors.dart';

/// Map screen with a "park here" feature — saves the bike's last known spot
/// locally so you can find it later.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  LatLng? _me;
  LatLng? _parked;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadParked();
    await _locate();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadParked() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('park_lat');
    final lng = prefs.getDouble('park_lng');
    if (lat != null && lng != null) _parked = LatLng(lat, lng);
  }

  Future<void> _locate() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      _me = LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      /* location unavailable */
    }
  }

  Future<void> _parkHere() async {
    if (_me == null) await _locate();
    final here = _me;
    if (here == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('park_lat', here.latitude);
    await prefs.setDouble('park_lng', here.longitude);
    setState(() => _parked = here);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Parking spot saved')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final center =
        _me ?? _parked ?? const LatLng(35.09, 138.93); // Yamaha HQ-ish
    return Scaffold(
      appBar: AppBar(
        title: const Text('Map'),
        actions: [
          if (_parked != null)
            IconButton(
              tooltip: 'Clear parking',
              icon: const Icon(Icons.layers_clear_rounded),
              onPressed: () async {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('park_lat');
                await prefs.remove('park_lng');
                setState(() => _parked = null);
              },
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : FlutterMap(
              mapController: _map,
              options: MapOptions(initialCenter: center, initialZoom: 15),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.motocompanion.moto_companion',
                ),
                MarkerLayer(
                  markers: [
                    if (_me != null)
                      Marker(
                        point: _me!,
                        child: const Icon(
                          Icons.my_location_rounded,
                          color: AppColors.info,
                          size: 26,
                        ),
                      ),
                    if (_parked != null)
                      Marker(
                        point: _parked!,
                        width: 40,
                        height: 40,
                        child: const Icon(
                          Icons.local_parking_rounded,
                          color: AppColors.accent,
                          size: 34,
                        ),
                      ),
                  ],
                ),
              ],
            ),
      // Scaffold positions FABs ignoring bottom padding, so lift it by the
      // floating nav bar's height (which the shell adds to padding.bottom).
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        child: FloatingActionButton.extended(
          onPressed: _parkHere,
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.bg,
          icon: const Icon(Icons.local_parking_rounded),
          label: const Text('Park here'),
        ),
      ),
    );
  }
}
