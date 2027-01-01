import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../models/user.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';

/// How long the splash shows at least. The session is restored from local
/// storage, not the network, so there is no reason to hold the launch: the
/// splash leaves as soon as the session is known (it used to wait a fixed
/// 2 s, then 500 ms).
const splashMinDuration = Duration.zero;

/// Length of the logo's entrance animation. It never delays navigation.
const _logoAnimationDuration = Duration(milliseconds: 400);

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _minDurationElapsed = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _logoAnimationDuration,
    )..forward();
    Future.delayed(splashMinDuration, () {
      if (!mounted) return;
      _minDurationElapsed = true;
      _maybeNavigate();
    });
  }

  void _maybeNavigate() {
    if (_navigated || !_minDurationElapsed) return;
    final auth = ref.read(authProvider);
    if (auth.isLoading) return;
    _navigated = true;
    context.go(auth.value != null ? '/home' : '/login');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<User?>>(authProvider, (previous, next) {
      _maybeNavigate();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeNavigate());

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ScaleTransition(
              scale: CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
              child: FadeTransition(
                opacity: CurvedAnimation(
                  parent: _controller,
                  curve: const Interval(0, 0.6, curve: Curves.easeIn),
                ),
                child: Image.asset(
                  'assets/packurbag-logo.png',
                  height: 160,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Packurbag',
              style: AppTextStyles.display(color: AppTheme.textPrimary(context)),
            ),
          ],
        ),
      ),
    );
  }
}
