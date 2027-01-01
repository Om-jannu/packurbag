import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'models/nearby_traveler.dart';
import 'models/trip.dart';
import 'pages/login_page.dart';
import 'pages/register_page.dart';
import 'pages/reset_password_page.dart';
import 'pages/sos_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/forced_update_provider.dart';
import 'screens/blocked_travelers_screen.dart';
import 'screens/booking_import_screen.dart';
import 'screens/trip_planner_screen.dart';
import 'screens/before_you_leave_screen.dart';
import 'screens/bt_screen.dart';
import 'screens/change_password_screen.dart';
import 'screens/currency_cheatsheet_screen.dart';
import 'screens/currency_converter.dart';
import 'screens/delete_account_screen.dart';
import 'screens/emergency_card_screen.dart';
import 'screens/emergency_numbers_screen.dart';
import 'screens/entry_checklist_screen.dart';
import 'screens/gpt_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lost_phone_card_screen.dart';
import 'screens/main_screen.dart';
import 'screens/phrasebook_screen.dart';
import 'screens/profile_page.dart';
import 'screens/recovery_codes_screen.dart';
import 'screens/safety_checkin_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/translation_page.dart';
import 'screens/traveler_chat_screen.dart';
import 'screens/vault_backup_screen.dart';
import 'screens/time_zone_screen.dart';
import 'screens/trip_detail_screen.dart';
import 'screens/trip_recap_screen.dart';
import 'screens/split_requests_screen.dart';
import 'screens/trip_split_screen.dart';
import 'screens/upi_screenshot_screen.dart';
import 'screens/trips_screen.dart';
import 'screens/update_required_screen.dart';

const _publicRoutes = {'/splash', '/login', '/register', '/reset-password'};

/// Screens that stay reachable on a version below the server's minimum:
/// the blocking screen itself, SOS and the emergency tools. The splash is
/// allowed so session restore can finish.
const forcedUpdateAllowedRoutes = {
  '/update-required',
  '/splash',
  '/sos',
  '/safety/emergency-card',
  '/safety/emergency-numbers',
  '/safety/lost-phone',
};

/// Where an outdated version is sent: `/update-required` for every screen
/// that is not in [forcedUpdateAllowedRoutes], null otherwise (and always
/// null when not [blocked]).
///
/// Known limit: if the server's answer arrives while the user is already on
/// an allowed screen such as SOS, the block applies at the next navigation,
/// never over the emergency screen.
String? forcedUpdateRedirect({required bool blocked, required String location}) {
  if (!blocked) return null;
  return forcedUpdateAllowedRoutes.contains(location) ? null : '/update-required';
}

/// Notifies go_router to re-run its `redirect` whenever auth state changes —
/// without this, a session dying mid-use (e.g. a revoked refresh token)
/// would only be caught the next time the user manually navigates.
class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier(Ref ref) {
    ref.listen(authProvider, (previous, next) => notifyListeners());
    ref.listen(
      forcedUpdateProvider.select((state) => state.blocked),
      (previous, next) => notifyListeners(),
    );
  }
}

/// Single route table replacing the ad hoc `Navigator.push` calls scattered
/// across the pre-revamp app.
final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _AuthRefreshNotifier(ref);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      // First: an outdated version only reaches the blocking screen and the
      // safety tools. The blocking screen needs no sign-in.
      final blocked = ref.read(forcedUpdateProvider).blocked;
      final forced = forcedUpdateRedirect(
        blocked: blocked,
        location: state.matchedLocation,
      );
      if (forced != null) return forced;
      if (state.matchedLocation == '/update-required') {
        // Blocked: stay. Not (or no longer) blocked: nothing to show here.
        return blocked ? null : '/splash';
      }
      final auth = ref.read(authProvider);
      if (auth.isLoading) return null;

      final isLoggedIn = auth.value != null;
      final isPublicRoute = _publicRoutes.contains(state.matchedLocation);

      if (!isLoggedIn && !isPublicRoute) return '/login';
      if (isLoggedIn && state.matchedLocation != '/splash' && isPublicRoute) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/update-required',
        builder: (context, state) => const UpdateRequiredScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) =>
            ResetPasswordPage(initialEmail: state.extra as String?),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainScreen(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/trips', builder: (context, state) => const TripsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/translate',
                builder: (context, state) => const TranslationPage()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/nearby-chat',
                builder: (context, state) => const BtScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfilePage()),
          ]),
        ],
      ),
      GoRoute(
        path: '/trips/detail',
        builder: (context, state) =>
            TripDetailScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/ai-planner',
        builder: (context, state) => TripPlannerScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/booking-import',
        builder: (context, state) => BookingImportScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/currency-converter',
        builder: (context, state) => const CurrencyConverter(),
      ),
      GoRoute(
        path: '/currency-converter/cheatsheet',
        builder: (context, state) => const CurrencyCheatSheetScreen(),
      ),
      GoRoute(
        path: '/trips/recap',
        builder: (context, state) => TripRecapScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/trips/checklist',
        builder: (context, state) => EntryChecklistScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/trips/split',
        builder: (context, state) => TripSplitScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/expenses/from-screenshot',
        builder: (context, state) =>
            UpiScreenshotScreen(imagePath: state.extra is String ? state.extra as String : ''),
      ),
      GoRoute(
        path: '/translate/phrasebook',
        builder: (context, state) => const PhrasebookScreen(),
      ),
      GoRoute(
        path: '/trips/before-you-leave',
        builder: (context, state) => BeforeYouLeaveScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/trips/time-zone',
        builder: (context, state) => TimeZoneScreen(trip: state.extra as Trip),
      ),
      GoRoute(
        path: '/safety/lost-phone',
        builder: (context, state) => const LostPhoneCardScreen(),
      ),
      GoRoute(
        path: '/safety/emergency-card',
        builder: (context, state) =>
            EmergencyCardScreen(fromSos: state.extra == 'fromSos'),
      ),
      GoRoute(
        path: '/safety/emergency-numbers',
        builder: (context, state) => const EmergencyNumbersScreen(),
      ),
      GoRoute(
        path: '/safety/check-in',
        builder: (context, state) => const SafetyCheckInScreen(),
      ),
      GoRoute(
        path: '/ai-chat',
        builder: (context, state) => const GptScreen(),
      ),
      GoRoute(
        path: '/account/change-password',
        builder: (context, state) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/account/recovery-codes',
        builder: (context, state) => const RecoveryCodesScreen(),
      ),
      GoRoute(
        path: '/account/vault-backup',
        builder: (context, state) => const VaultBackupScreen(),
      ),
      GoRoute(
        path: '/account/delete',
        builder: (context, state) => const DeleteAccountScreen(),
      ),
      GoRoute(
        path: '/split-requests',
        builder: (context, state) => const SplitRequestsScreen(),
      ),
      GoRoute(
        path: '/account/blocked',
        builder: (context, state) => const BlockedTravelersScreen(),
      ),
      GoRoute(
        path: '/sos',
        builder: (context, state) => const SosScreen(),
      ),
      GoRoute(
        path: '/nearby/chat',
        builder: (context, state) =>
            TravelerChatScreen(traveler: state.extra as NearbyTraveler),
      ),
    ],
  );
});
