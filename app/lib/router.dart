import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'home/skeleton_home_screen.dart';

/// مسارات التطبيق. يُضاف إليها مسار الضيف (FE-06) ومسارات الطفل
/// ومنطقة ولي الأمر (PD-01) لاحقاً.
///
/// لا `restorationScopeId` للموجّه (ADR-000 البند 1).
abstract final class AppRoutes {
  static const String home = '/';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.home,
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const SkeletonHomeScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
