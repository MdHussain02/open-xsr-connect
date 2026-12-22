import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/mono_tiles.dart';
import '../fuel/fuel_cost.dart';
import '../fuel/petrol_price.dart';
import 'compass.dart';
import 'directions.dart';
import 'map_widgets.dart';
import 'voice.dart';

/// Map with place search, routes, turn-by-turn guidance and the parked bike.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key, this.api = const DirectionsApi()});
  final DirectionsApi api;

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen>
    with TickerProviderStateMixin {
  final _map = MapController();
  final _query = TextEditingController();
  final _queryFocus = FocusNode();
  bool _loading = true;
  bool _mapReady = false;

  // Position.
  StreamSubscription<Position>? _positions;
  StreamSubscription<double>? _compass;
  Position? _fix;
  LatLng? _me;
  double? _heading;
  bool _locating = false;
  bool _follow = true; // off once the rider moves the map
  bool _visible = false;
  Timer? _stale;

  // Between two GPS positions the arrow and the camera glide.
  late final _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..addListener(_onGlide);
  LatLng? _glideFrom, _glideTo;
  double _turnFrom = 0;
  double? _turnBy; // null while the compass sets the direction

  // Parked bike.
  LatLng? _parked;
  bool _parking = false;

  // Search and route.
  bool _searching = false;
  List<Place>? _results;
  Place? _to;
  bool _walking = false;
  bool _routing = false;
  RoutePlan? _plan;

  // Guidance: the map leans back like a road ahead.
  bool _guiding = false;
  RouteProgress? _progress;
  int _offRoute = 0;

  // Spoken directions.
  static const _voice = Voice();
  VoiceGuide? _guide;
  bool _muted = false;
  bool _voiceProblemShown = false;
  DateTime _lastRoute = DateTime(0);
  late final _tilt = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..addListener(_onTilt);
  Size _view = Size.zero;

  @override
  void initState() {
    super.initState();
    // Without new positions the rider has stopped: don't keep the old speed.
    _stale = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_visible && mounted) setState(() {});
    });
    _init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The tab stays alive in the background; only use GPS when needed.
    _visible = TickerMode.valuesOf(context).enabled;
    _updateGps();
    if (_guiding) WakelockPlus.enable(); // turning the phone may have ended it
  }

  @override
  void dispose() {
    if (_guiding) WakelockPlus.disable();
    _stale?.cancel();
    _positions?.cancel();
    _compass?.cancel();
    if (_guiding) _voice.stop();
    _glide.dispose();
    _tilt.dispose();
    _query.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- position

  /// Shows the map at the last known position straight away, then moves to
  /// the real one. GPS can take minutes indoors, so nothing waits for it.
  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('park_lat');
    final lng = prefs.getDouble('park_lng');
    if (lat != null && lng != null) _parked = LatLng(lat, lng);
    _muted = prefs.getBool('voice_muted') ?? false;
    try {
      if (await _mayLocate()) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) _me = LatLng(last.latitude, last.longitude);
      }
    } catch (_) {
      /* no last position */
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _updateGps();
    await _locate();
  }

  Future<bool> _mayLocate() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    return perm != LocationPermission.denied &&
        perm != LocationPermission.deniedForever;
  }

  void _updateGps() {
    if (!_loading && _visible) {
      _compass ??= compassHeadings().listen(
        _onCompass,
        onError: (Object _) {}, // no compass: the direction comes from riding
      );
    } else {
      _compass?.cancel();
      _compass = null;
    }
    final want = !_loading && (_visible || _guiding);
    if (!want) {
      _positions?.cancel();
      _positions = null;
      return;
    }
    // The phone has one GPS feed for the whole app and its first user sets
    // it up, so these must be the ride recorder's settings.
    _positions ??=
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 4,
          ),
        ).listen(
          _onFix,
          onError: (Object _) {
            _positions?.cancel();
            _positions = null;
          },
        );
  }

  bool get _fresh {
    final f = _fix;
    return f != null && DateTime.now().difference(f.timestamp).inSeconds < 6;
  }

  double? get _kmh => _fix == null ? null : (_fresh ? _fix!.speed * 3.6 : 0);

  /// Fast enough for GPS to know the direction. A compass is worse then: the
  /// bike's metal and a magnetic mount pull it off.
  static bool _moving(Position p) => p.speed > 1.5;

  /// Standing still, the arrow (and the map while guiding) turns with the
  /// phone.
  void _onCompass(double degrees) {
    final f = _fix;
    if (!mounted || (_fresh && f != null && _moving(f))) return;
    final now = _heading ?? degrees;
    final turn = turnBetween(now, degrees);
    // Ignore sensor jitter, and smooth out the rest.
    if (_heading != null && turn.abs() < 2) return;
    setState(() => _heading = (now + turn * 0.3) % 360);
    if (_guiding) _aim();
  }

  void _onFix(Position p) {
    if (!mounted) return;
    _fix = p;
    var at = LatLng(p.latitude, p.longitude);
    var heading = _moving(p) ? p.heading : null;
    final plan = _plan;
    if (_guiding && plan != null) {
      final now = plan.progressAt(at, last: _progress);
      _progress = now;
      if (now.offM < 35) {
        at = now.at;
        if (heading != null) heading = now.bearing;
      }
      if (plan.metersLeft(now) < 30 && now.offM < 50) {
        _say('You\'ve arrived');
        _stopGuiding();
        _speak('You have arrived');
      } else if (now.offM > math.max(60, p.accuracy * 1.5)) {
        _offRoute++;
        if (_offRoute >= 3 &&
            !_routing &&
            DateTime.now().difference(_lastRoute).inSeconds > 15) {
          _findRoute(from: LatLng(p.latitude, p.longitude));
        }
      } else {
        _offRoute = 0;
        final words = _guide?.next(now, metersPerSecond: p.speed);
        if (words != null) _speak(words);
      }
    }
    if (!_guiding &&
        plan != null &&
        !_routing &&
        DateTime.now().difference(_lastRoute).inSeconds > 15 &&
        plan.progressAt(at).offM > 200) {
      _findRoute(from: at);
    }
    _glideFrom = _me ?? at;
    _glideTo = at;
    _turnFrom = _heading ?? heading ?? 0;
    _turnBy = heading == null ? null : turnBetween(_turnFrom, heading);
    MediaQuery.disableAnimationsOf(context)
        ? _glide.value = 1
        : _glide.forward(from: 0);
  }

  void _onGlide() {
    final a = _glideFrom, b = _glideTo;
    if (a == null || b == null) return;
    final t = Curves.easeInOut.transform(_glide.value);
    setState(() {
      _me = LatLng(
        a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );
      final turn = _turnBy;
      if (turn != null) _heading = (_turnFrom + turn * t) % 360;
    });
    _aim();
  }

  // --------------------------------------------------------------- camera

  void _onTilt() {
    setState(() {});
    _aim();
  }

  static const _lean = 0.75; // radians
  static const _depth = 0.0008;

  /// Keeps the rider in view: low on a leaning, heading-up map while guiding,
  /// centered otherwise.
  void _aim() {
    final me = _me;
    if (!_mapReady || me == null || _view.isEmpty) return;
    if (_guiding) {
      final t = _tilt.value;
      // Where the rider should be on screen, up from the bottom, worked back
      // onto the leaning map.
      final up = _view.height * 0.42;
      final onMap =
          up / (math.cos(_lean * t) - _depth * math.sin(_lean * t) * up);
      final mapH = _view.height * (1 + 0.9 * t);
      _map.rotate(-(_heading ?? 0));
      _map.move(me, 17, offset: Offset(0, mapH / 2 - onMap));
    } else if (_follow && _plan == null && _tilt.value == 0) {
      _map.move(me, math.max(_map.camera.zoom, 15));
    }
  }

  bool get _sideways => _view.width > _view.height;

  void _showRoute() {
    final plan = _plan;
    if (plan == null || !_mapReady) return;
    _follow = false;
    _map.rotate(0);
    final inset = MediaQuery.paddingOf(context);
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: plan.points,
        maxZoom: 17,
        padding: EdgeInsets.fromLTRB(
          _sideways ? 420 : 50,
          inset.top + (_sideways ? 30 : 100),
          50,
          // The route panel covers the bottom of an upright phone.
          inset.bottom + (_sideways ? 30 : 375),
        ),
      ),
    );
  }

  /// Finds the current position. Null when there is none in time.
  Future<LatLng?> _locate() async {
    final f = _fix;
    if (_fresh && f != null && f.accuracy < 40) {
      return LatLng(f.latitude, f.longitude);
    }
    if (mounted) setState(() => _locating = true);
    Position? p;
    try {
      if (await _mayLocate()) {
        p = await Geolocator.getCurrentPosition(
          timeLimit: const Duration(seconds: 20),
        );
      }
    } catch (_) {
      /* location off, or no signal in time */
    }
    if (mounted) {
      setState(() => _locating = false);
      if (p != null) _onFix(p);
    }
    return p == null ? null : LatLng(p.latitude, p.longitude);
  }

  Future<void> _goToMe() async {
    _follow = true;
    if (_plan != null && !_guiding) return _showRoute();
    if (_mapReady) _map.rotate(0);
    _aim();
    if (await _locate() == null) _say(_noPosition);
  }

  static const _noPosition =
      'Couldn\'t find your position. Check that Location is on, or try again '
      'outside.';

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------------------------------------------------- search and routes

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.isEmpty || _searching) return;
    _queryFocus.unfocus();
    setState(() {
      _searching = true;
      _results = null;
    });
    try {
      final found = await widget.api.search(q, near: _me);
      if (!mounted) return;
      setState(() => _results = found);
    } catch (_) {
      _say('Search didn\'t work. Check your internet connection.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _choose(Place to, {bool walking = false}) async {
    ref.read(petrolPriceProvider.notifier).refresh();
    _queryFocus.unfocus();
    _query.clear();
    setState(() {
      _results = null;
      _to = to;
      _walking = walking;
      _plan = null;
    });
    if (_mapReady) {
      _follow = false;
      _map.move(to.at, 15);
    }
    await _findRoute();
  }

  Future<void> _findRoute({LatLng? from}) async {
    final to = _to;
    if (to == null) return;
    _lastRoute = DateTime.now();
    setState(() => _routing = true);
    String? problem;
    try {
      // The last known position will do to plan; [_onFix] plans again if the
      // rider turns out to be somewhere else.
      final start = from ?? _me ?? await _locate();
      if (start == null) {
        problem = _noPosition;
      } else {
        final plan = await widget.api.route(start, to.at, walking: _walking);
        // The rider may have closed or changed the route meanwhile.
        if (!mounted || !identical(_to, to)) return;
        setState(() {
          _plan = plan;
          _progress = null;
          _offRoute = 0;
          if (_guiding) _progress = plan.progressAt(start);
        });
        _guiding ? _speakRoute('New route.') : _showRoute();
      }
    } catch (_) {
      // While guiding, the old route stays and a new try follows.
      if (!_guiding) {
        problem = 'Couldn\'t find a route. Check your internet connection.';
      }
    } finally {
      if (mounted && identical(_to, to)) setState(() => _routing = false);
    }
    if (problem != null && identical(_to, to)) _say(problem);
  }

  void _start() {
    final plan = _plan, me = _me;
    if (plan == null || me == null) return;
    setState(() {
      _guiding = true;
      _progress = plan.progressAt(me);
      _heading = _progress!.bearing;
      _offRoute = 0;
    });
    WakelockPlus.enable();
    _updateGps();
    _aim();
    _tilt.forward();
    _speakRoute(_walking ? 'Start walking.' : 'Starting your ride.');
  }

  /// Starts the spoken directions for the current route.
  void _speakRoute(String opening) {
    final plan = _plan, p = _progress;
    if (plan == null || p == null) return;
    final guide = _guide = VoiceGuide(plan, walking: _walking);
    _speak('$opening ${guide.now(p)}');
  }

  Future<void> _speak(String text) async {
    if (_muted || await _voice.speak(text) || _voiceProblemShown) return;
    _voiceProblemShown = true;
    _say(
      'Your phone has no English voice. Add one in the phone\'s '
      'text-to-speech settings.',
    );
  }

  Future<void> _toggleVoice() async {
    setState(() => _muted = !_muted);
    final guide = _guide, p = _progress;
    if (_muted) {
      _voice.stop();
    } else if (guide != null && p != null) {
      _speak(guide.now(p));
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('voice_muted', _muted);
  }

  void _stopGuiding() {
    if (!_guiding) return;
    _guide = null;
    _voice.stop();
    // Turned sideways, the app itself keeps the screen on.
    if (MediaQuery.orientationOf(context) == Orientation.portrait) {
      WakelockPlus.disable();
    }
    setState(() {
      _guiding = false;
      _to = null;
      _plan = null;
      _progress = null;
      _routing = false;
      _follow = true;
    });
    _updateGps();
    _map.rotate(0);
    _tilt.reverse();
  }

  void _clearRoute() {
    setState(() {
      _to = null;
      _plan = null;
      _routing = false;
      _follow = true;
    });
    _aim();
  }

  // -------------------------------------------------------------- parking

  /// Always uses a new position: an older one may be from before a ride.
  Future<void> _parkHere() async {
    setState(() => _parking = true);
    final here = await _locate();
    if (here != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('park_lat', here.latitude);
      await prefs.setDouble('park_lng', here.longitude);
    }
    if (!mounted) return;
    setState(() {
      _parking = false;
      if (here != null) _parked = here;
    });
    _say(here == null ? _noPosition : 'Parking spot saved');
  }

  Future<void> _forgetParking() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('park_lat');
    await prefs.remove('park_lng');
    if (!mounted) return;
    setState(() => _parked = null);
    _clearRoute();
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final inset = MediaQuery.paddingOf(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, box) {
          final turned =
              !_view.isEmpty && _sideways != box.maxWidth > box.maxHeight;
          _view = box.biggest;
          if (turned) {
            // The map has its new shape after this frame: fit it again.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              _plan != null && !_guiding ? _showRoute() : _aim();
            });
          }
          return Stack(
            fit: StackFit.expand,
            children: [
              _leaningMap(),
              _shade(),
              Positioned(
                top: inset.top + 10,
                left: inset.left + 14,
                right: inset.right + 14,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: _guiding
                        ? _banner()
                        // Sideways, the route needs the room.
                        : _sideways && _to != null
                        ? const SizedBox()
                        : _searchBox(),
                  ),
                ),
              ),
              Positioned(
                left: inset.left + 14,
                right: inset.right + 14,
                bottom: inset.bottom + 10,
                child: _bottom(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _leaningMap() {
    // Leaning back shows more road, so the map grows as it leans.
    final t = Curves.easeInOut.transform(_tilt.value);
    final grow = 1 + 0.9 * _tilt.value;
    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.bottomCenter,
        minWidth: _view.width * grow,
        maxWidth: _view.width * grow,
        minHeight: _view.height * grow,
        maxHeight: _view.height * grow,
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, _depth)
            ..rotateX(-_lean * t),
          child: _flatMap(),
        ),
      ),
    );
  }

  Widget _flatMap() {
    final known = _me ?? _parked;
    final plan = _plan;
    final p = _progress;
    final line = plan == null
        ? null
        : [
            if (p != null) p.at,
            ...plan.points.skip(p == null ? 0 : p.segment + 1),
          ];
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        backgroundColor: const Color(0xFF0E0E0E),
        // With no position at all, show the whole region instead.
        initialCenter: known ?? const LatLng(20, 90),
        initialZoom: known == null ? 3 : 15,
        maxZoom: 19,
        interactionOptions: InteractionOptions(
          flags: _guiding ? InteractiveFlag.none : InteractiveFlag.all,
        ),
        onMapReady: () => _mapReady = true,
        onPositionChanged: (_, byHand) {
          if (byHand) _follow = false;
        },
        onTap: (_, _) => _queryFocus.unfocus(),
        onLongPress: (_, at) {
          if (_guiding) return;
          _choose(Place(name: 'Dropped pin', detail: '', at: at));
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.motocompanion.moto_companion',
          tileBuilder: monoTile,
        ),
        if (line != null && line.length > 1)
          PolylineLayer(
            polylines: [
              Polyline(
                points: line,
                strokeWidth: 20,
                color: const Color(0x24FFFFFF),
              ),
              Polyline(
                points: line,
                strokeWidth: 12,
                color: const Color(0x40FFFFFF),
              ),
              Polyline(points: line, strokeWidth: 6, color: Colors.white),
            ],
          ),
        MarkerLayer(
          markers: [
            if (_parked != null)
              Marker(
                point: _parked!,
                width: 38,
                height: 38,
                rotate: true,
                child: const MapPin(icon: Icons.two_wheeler_rounded),
              ),
            if (_to != null && _to!.at != _parked)
              Marker(
                point: _to!.at,
                width: 38,
                height: 38,
                rotate: true,
                child: const MapPin(icon: Icons.flag_rounded),
              ),
            if (_me != null)
              Marker(
                point: _me!,
                width: 64,
                height: 64,
                child: RiderMarker(heading: _heading),
              ),
          ],
        ),
      ],
    );
  }

  /// Fades the map into black at the top and bottom, behind the controls.
  Widget _shade() => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [
            Colors.black,
            Color(0x00000000),
            Color(0x00000000),
            Color(0xE6000000),
          ],
          // Higher while guiding, to cover the horizon.
          stops: [_tilt.value * 0.26, 0.16 + _tilt.value * 0.28, 0.66, 1],
        ),
      ),
    ),
  );

  Widget _banner() {
    final plan = _plan, p = _progress;
    if (plan == null || p == null) return const SizedBox();
    final (step, meters) = plan.nextStep(p);
    return TurnBanner(step: step, meters: meters);
  }

  Widget _searchBox() {
    final results = _results;
    return MapPanel(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _query,
            focusNode: _queryFocus,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'Where to?',
              hintStyle: const TextStyle(color: AppColors.textMid),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 17),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(15),
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : ListenableBuilder(
                      listenable: _query,
                      builder: (context, _) =>
                          _query.text.isEmpty && results == null
                          ? const SizedBox()
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _query.clear();
                                setState(() => _results = null);
                              },
                            ),
                    ),
            ),
          ),
          if (results != null) ...[
            const Divider(height: 1),
            if (results.isEmpty)
              const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text('No place found. Try adding the town or city.'),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: _view.height * 0.45),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final r in results)
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(
                          r.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: r.detail.isEmpty
                            ? null
                            : Text(
                                r.detail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                        onTap: () => _choose(r),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _bottom() {
    final speed = MapSpeed(kmh: _kmh);
    final locate = _guiding
        ? MapRoundButton(
            icon: _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            tooltip: _muted ? 'Turn voice on' : 'Turn voice off',
            onPressed: _toggleVoice,
          )
        : MapRoundButton(
            icon: _plan == null
                ? Icons.my_location_rounded
                : Icons.route_rounded,
            tooltip: _plan == null ? 'Go to my position' : 'Show the route',
            busy: _locating,
            onPressed: _goToMe,
          );
    final panel = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: _sideways ? 380 : 460),
      child: _guiding
          ? _guidePanel()
          : _to != null
          ? _routePanel(_to!)
          : _parkButtons(),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_sideways)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Align(alignment: Alignment.bottomLeft, child: panel),
              ),
              const SizedBox(width: 14),
              locate,
              const SizedBox(width: 14),
              speed,
            ],
          )
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [speed, const Spacer(), locate],
          ),
          const SizedBox(height: 10),
          Align(alignment: Alignment.bottomLeft, child: panel),
        ],
        const Padding(
          padding: EdgeInsets.only(top: 6, left: 4),
          child: Text(
            '© OpenStreetMap contributors',
            style: TextStyle(color: AppColors.textMid, fontSize: 10),
          ),
        ),
      ],
    );
  }

  Widget _parkButtons() => Row(
    children: [
      Expanded(
        child: FilledButton.icon(
          onPressed: _parking ? null : _parkHere,
          icon: const Icon(Icons.local_parking_rounded),
          label: Text(_parking ? 'Finding…' : 'Park here'),
        ),
      ),
      if (_parked != null) ...[
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xF2121212),
            ),
            onPressed: () => _choose(
              Place(name: 'My parked bike', detail: '', at: _parked!),
              walking: true,
            ),
            icon: const Icon(Icons.two_wheeler_rounded),
            label: const Text('Find my bike'),
          ),
        ),
      ],
    ],
  );

  Widget _routePanel(Place to) {
    final plan = _plan;
    // Walking to the parked bike burns no petrol.
    final costs = ref.watch(fuelCostsProvider);
    final cost = plan == null || _walking
        ? null
        : costs.trip(plan.meters / 1000);
    return MapPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  to.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Close route',
                icon: const Icon(Icons.close_rounded),
                onPressed: _clearRoute,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (plan != null)
            TripFigures(
              seconds: plan.seconds,
              meters: plan.meters,
              cost: cost == null ? null : '≈${costs.prices.about(cost)}',
            )
          else
            Text(_routing ? 'Finding the best route…' : 'No route yet'),
          if (cost != null) ...[
            const SizedBox(height: 10),
            Text(
              'About ${costs.prices.about(cost * 2)} there and back. Based on '
              '${costs.mileage.source.label}, '
              '${costs.mileage.kmPerL.toStringAsFixed(0)} km/L.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _routing ? null : (plan == null ? _findRoute : _start),
            icon: Icon(
              plan == null ? Icons.refresh_rounded : Icons.navigation_rounded,
            ),
            label: Text(
              plan == null
                  ? (_routing ? 'Finding route' : 'Try again')
                  : (_walking ? 'Start walking' : 'Start ride'),
            ),
          ),
          if (_parked != null && to.at == _parked)
            TextButton(
              onPressed: _forgetParking,
              child: const Text('Remove parking spot'),
            ),
        ],
      ),
    );
  }

  Widget _guidePanel() {
    final plan = _plan, p = _progress;
    if (plan == null || p == null) return const SizedBox();
    return MapPanel(
      child: Row(
        children: [
          Expanded(
            child: _routing
                ? const Text('Finding a new route…')
                : TripFigures(
                    seconds: plan.secondsLeft(p),
                    meters: plan.metersLeft(p),
                  ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(72, 48)),
            onPressed: _stopGuiding,
            child: const Text('End'),
          ),
        ],
      ),
    );
  }
}
