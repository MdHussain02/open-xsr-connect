import 'package:go_router/go_router.dart';

import '../../data/ride.dart';
import '../../features/about/about_screen.dart';
import '../../features/connect/connect_screen.dart';
import '../../features/connect/scan_bike_code_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/fuel/fuel_screen.dart';
import '../../features/map/map_screen.dart';
import '../../features/notifications/meter_notifications_screen.dart';
import '../../features/rides/ride_detail_screen.dart';
import '../../features/rides/rides_screen.dart';
import '../../features/settings/auto_connect_screen.dart';
import '../../features/settings/bike_log_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/tour/tour_screen.dart';
import 'nav_scaffold.dart';

final appRouter = GoRouter(
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      builder: (_, __) => const SplashScreen(),
    ),
    GoRoute(
      path: '/tour',
      builder: (_, state) =>
          TourScreen(initialPage: state.extra as int? ?? 0),
    ),
    GoRoute(
      path: '/connect',
      builder: (_, __) => const ConnectScreen(),
    ),
    GoRoute(
      path: '/meter-notifications',
      builder: (_, __) => const MeterNotificationsScreen(),
    ),
    GoRoute(
      path: '/scan-bike',
      builder: (_, __) => const ScanBikeCodeScreen(),
    ),
    GoRoute(
      path: '/fuel',
      builder: (_, __) => const FuelScreen(),
    ),
    GoRoute(
      path: '/auto-connect',
      builder: (_, __) => const AutoConnectScreen(),
    ),
    GoRoute(
      path: '/bike-log',
      builder: (_, __) => const BikeLogScreen(),
    ),
    GoRoute(
      path: '/about',
      builder: (_, __) => const AboutScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (_, __, shell) => NavScaffold(shell: shell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, __) => const DashboardScreen(),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/rides',
            builder: (_, __) => const RidesScreen(),
            routes: [
              GoRoute(
                path: 'detail',
                builder: (_, state) =>
                    RideDetailScreen(ride: state.extra as Ride),
              ),
            ],
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/map',
            builder: (_, __) => const MapScreen(),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/settings',
            builder: (_, __) => const SettingsScreen(),
          ),
        ]),
      ],
    ),
  ],
);
