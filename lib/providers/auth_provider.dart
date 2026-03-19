// ── lib/providers/auth_provider.dart ─────────────────────────────────────────
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/models.dart';
import '../services/api_service.dart';

// ─── Auth ─────────────────────────────────────────────────────────────────────

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState(status: AuthStatus.unknown)) {
    _init();
  }

  Future<void> _init() async {
    final loggedIn = await apiService.isLoggedIn();
    if (loggedIn) {
      final user = await apiService.getStoredUser();
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } else {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login(String loginId, String password) async {
    state = state.copyWith(status: AuthStatus.unknown, error: null);
    try {
      final user = await apiService.login(loginId: loginId, password: password);
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
      rethrow;
    }
  }

  Future<void> register({
    required String firstName, required String lastName,
    required String phone, required String email, required String password,
  }) async {
    state = state.copyWith(status: AuthStatus.unknown, error: null);
    try {
      final user = await apiService.register(
        firstName: firstName, lastName: lastName,
        phone: phone, email: email, password: password,
      );
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (e) {
      state = AuthState(
        status: AuthStatus.unauthenticated,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
      rethrow;
    }
  }

  Future<void> logout() async {
    await apiService.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (_) => AuthNotifier(),
);

// ─── Platform Connections ─────────────────────────────────────────────────────

class ConnectionsNotifier extends StateNotifier<AsyncValue<List<PlatformConnection>>> {
  ConnectionsNotifier() : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() => apiService.getPlatformConnections());
  }

  void updateConnection(PlatformConnection conn) {
    final current = state.valueOrNull ?? [];
    final updated = current.map((c) =>
        c.platform == conn.platform ? conn : c).toList();
    // If not found, add it
    if (!updated.any((c) => c.platform == conn.platform)) updated.add(conn);
    state = AsyncValue.data(updated);
  }

  void removeConnection(SocialPlatform platform) {
    final current = state.valueOrNull ?? [];
    state = AsyncValue.data(
      current.map((c) => c.platform == platform
          ? c.copyWith(connected: false)
          : c).toList(),
    );
  }
}

final connectionsProvider =
    StateNotifierProvider<ConnectionsNotifier, AsyncValue<List<PlatformConnection>>>(
  (_) => ConnectionsNotifier(),
);

// ─── Unified Feed ─────────────────────────────────────────────────────────────

final feedProvider = FutureProvider.family<List<FeedPost>, List<SocialPlatform>>(
  (ref, platforms) => apiService.getFeed(
    platforms: platforms.isEmpty ? null : platforms,
  ),
);

// ─── Unified Inbox ────────────────────────────────────────────────────────────

final inboxProvider = FutureProvider.family<List<InboxThread>, List<SocialPlatform>>(
  (ref, platforms) => apiService.getInboxThreads(
    platforms: platforms.isEmpty ? null : platforms,
  ),
);

final threadProvider = FutureProvider.family<InboxThread, String>(
  (ref, threadId) => apiService.getThreadMessages(threadId),
);

// ─── Contacts ─────────────────────────────────────────────────────────────────

final contactsProvider = FutureProvider.family<List<UnifiedContact>, String>(
  (ref, search) => apiService.getContacts(search: search.isEmpty ? null : search),
);

// ─── Admin ────────────────────────────────────────────────────────────────────

final usersListProvider = FutureProvider<List<UserProfile>>(
  (ref) => apiService.getAllUsers(),
);

final userDetailProvider = FutureProvider.family<UserProfile, int>(
  (ref, id) => apiService.getUserDetail(id),
);