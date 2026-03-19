// ── lib/router.dart ───────────────────────────────────────────────────────────
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'models/models.dart';
import 'providers/auth_provider.dart';
import 'screens/auth_screens.dart';
import 'screens/home_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/camera_screen.dart';
import 'screens/user_detail_screen.dart';
import 'screens/permission_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  ref.keepAlive();
  final listenable = AuthRefreshListenable(ref);

  return GoRouter(
    initialLocation: '/welcome',
    refreshListenable: listenable,
    redirect: (context, state) {
      final auth      = ref.read(authProvider);
      final isAuth    = auth.status == AuthStatus.authenticated;
      final isUnknown = auth.status == AuthStatus.unknown;
      final onPublic  = ['/welcome', '/login', '/register']
          .any((p) => state.fullPath?.startsWith(p) ?? false);

      if (isUnknown) return null;
      if (!isAuth && !onPublic) return '/welcome';
      if (isAuth  &&  onPublic) return '/home';
      return null;
    },
    routes: [
      // ── Public ──────────────────────────────────────────────────────────
      GoRoute(path: '/welcome',  builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/login',    builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, __) => const RegisterScreen()),

      // ── Authenticated ────────────────────────────────────────────────────
      GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),

      // ── Chat / Thread (Inbox → tap a conversation) ────────────────────
      GoRoute(
        path: '/chat/:threadId',
        builder: (_, state) {
          final threadId   = state.pathParameters['threadId'] ?? '';
          final platformStr = state.uri.queryParameters['platform'] ?? 'whatsapp';
          final platform   = SocialPlatform.values.firstWhere(
            (p) => p.name == platformStr,
            orElse: () => SocialPlatform.whatsapp,
          );
          return ChatScreen(threadId: threadId, platform: platform);
        },
      ),

      // ── Camera ──────────────────────────────────────────────────────────
      GoRoute(
        path: '/camera',
        builder: (_, state) {
          final ownerId = int.tryParse(
                  state.uri.queryParameters['owner'] ?? '0') ??
              0;
          return CameraScreen(ownerId: ownerId);
        },
      ),

      // ── Permissions ──────────────────────────────────────────────────────
      GoRoute(
        path: '/permissions',
        builder: (_, state) => PermissionScreen(
          onComplete: () => state.extra as VoidCallback? ?? () {},
        ),
      ),

      // ── Admin: User Detail ────────────────────────────────────────────────
      GoRoute(
        path: '/users/:id',
        builder: (_, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '0') ?? 0;
          return UserDetailScreen(userId: id);
        },
      ),
    ],
  );
});

class AuthRefreshListenable extends ChangeNotifier {
  AuthRefreshListenable(Ref ref) {
    ref.listen(authProvider, (_, __) => notifyListeners());
  }
}