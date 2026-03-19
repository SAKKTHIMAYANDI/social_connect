// ── lib/services/api_service.dart ────────────────────────────────────────────
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../constants.dart';
import '../models/models.dart';

class ApiService {
  late final Dio _dio;
  final _storage = const FlutterSecureStorage();

  ApiService() {
    _dio = Dio(BaseOptions(
      baseUrl:        AppConfig.odooBaseUrl,
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Content-Type': 'application/json'},
      followRedirects: false,
      validateStatus: (status) => status != null && status < 500,
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token   = await _storage.read(key: AppConfig.keyAccessToken);
        final session = await _storage.read(key: AppConfig.keySessionId);
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        if (session != null) {
          options.headers['Cookie'] = 'session_id=$session';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        if (error.response?.statusCode == 401) {
          // Re-login flow can be added here
        }
        handler.next(error);
      },
    ));
  }

  // ─── Auth (unchanged) ─────────────────────────────────────────────────────

  Future<UserProfile> register({
    required String firstName, required String lastName,
    required String phone, required String email, required String password,
  }) async {
    final resp = await _dio.post('/api/social_connect/register', data: {
      'first_name': firstName, 'last_name': lastName,
      'phone': phone, 'email': email, 'password': password,
    });
    _checkStatus(resp);
    final data = resp.data['data'];
    if (data['session_id']    != null) await _storage.write(key: AppConfig.keySessionId,    value: data['session_id']);
    if (data['access_token']  != null) await _storage.write(key: AppConfig.keyAccessToken,  value: data['access_token']);
    final user = UserProfile.fromJson(data);
    await _saveUser(user);
    return user;
  }

  Future<UserProfile> login({
    required String loginId, required String password,
  }) async {
    final resp = await _dio.post('/api/social_connect/login', data: {
      'login': loginId, 'password': password,
    });
    _checkStatus(resp);
    final data = resp.data['data'];
    if (data['session_id']    != null) await _storage.write(key: AppConfig.keySessionId,    value: data['session_id']);
    if (data['access_token']  != null) await _storage.write(key: AppConfig.keyAccessToken,  value: data['access_token']);
    final user = UserProfile.fromJson(data);
    await _saveUser(user);
    return user;
  }

  Future<UserProfile> getProfile() async {
    final resp = await _dio.get('/api/social_connect/profile');
    _checkStatus(resp);
    final user = UserProfile.fromJson(resp.data['data']);
    await _saveUser(user);
    return user;
  }

  Future<void> logout() async {
    try { await _dio.post('/api/social_connect/logout'); } catch (_) {}
    await _storage.deleteAll();
  }

  // ─── Platform Connections ─────────────────────────────────────────────────

  /// Called after OAuth — sends the token to Odoo for server-side storage
  /// and long-lived token exchange. Returns the populated PlatformConnection.
  Future<PlatformConnection> connectPlatform({
    required String platform,
    required String accessToken,
    required String handle,
    required String displayName,
    String? avatarUrl,
  }) async {
    final resp = await _dio.post('/api/social_connect/platform/connect', data: {
      'platform':     platform,
      'access_token': accessToken,
      'handle':       handle,
      'display_name': displayName,
      'avatar_url':   avatarUrl,
    });
    _checkStatus(resp);
    return PlatformConnection.fromJson(resp.data['data']);
  }

  Future<void> disconnectPlatform(String platform) async {
    await _dio.post('/api/social_connect/platform/disconnect',
        data: {'platform': platform});
  }

  /// Returns connection status for all 4 platforms
  Future<List<PlatformConnection>> getPlatformConnections() async {
    final resp = await _dio.get('/api/social_connect/platform/connections');
    _checkStatus(resp);
    final list = resp.data['data'] as List<dynamic>;
    return list.map((e) => PlatformConnection.fromJson(e)).toList();
  }

  // ─── Unified Feed ─────────────────────────────────────────────────────────

  /// Returns posts from all connected platforms, sorted newest-first.
  /// Odoo fetches from each platform's API using the stored long-lived tokens.
  Future<List<FeedPost>> getFeed({
    List<SocialPlatform>? platforms,
    int page = 1,
    int limit = 20,
  }) async {
    final resp = await _dio.get('/api/social_connect/feed', queryParameters: {
      'platforms': platforms?.map((p) => p.name).join(',') ?? 'all',
      'page':  page,
      'limit': limit,
    });
    _checkStatus(resp);
    final list = resp.data['data'] as List<dynamic>;
    return list.map((e) => FeedPost.fromJson(e)).toList();
  }

  /// Like/unlike a post on its native platform
  Future<void> likePost(String postId, SocialPlatform platform, bool like) async {
    await _dio.post('/api/social_connect/feed/like', data: {
      'post_id':  postId,
      'platform': platform.name,
      'like':     like,
    });
  }

  /// Post to one or more platforms simultaneously
  Future<void> createPost({
    required String text,
    List<File> media = const [],
    List<SocialPlatform> platforms = const [],
  }) async {
    final formData = FormData.fromMap({
      'text':      text,
      'platforms': platforms.map((p) => p.name).join(','),
      for (var i = 0; i < media.length; i++)
        'media_$i': await MultipartFile.fromFile(
            media[i].path, filename: media[i].path.split('/').last),
    });
    await _dio.post('/api/social_connect/feed/post', data: formData);
  }

  // ─── Unified Inbox ────────────────────────────────────────────────────────

  /// Returns all conversation threads from WhatsApp + Messenger + LinkedIn
  Future<List<InboxThread>> getInboxThreads({
    List<SocialPlatform>? platforms,
    int page = 1,
  }) async {
    final resp = await _dio.get('/api/social_connect/inbox', queryParameters: {
      'platforms': platforms?.map((p) => p.name).join(',') ?? 'all',
      'page': page,
    });
    _checkStatus(resp);
    final list = resp.data['data'] as List<dynamic>;
    return list.map((e) => InboxThread.fromJson(e)).toList();
  }

  /// Fetch all messages in a specific thread
  Future<InboxThread> getThreadMessages(String threadId) async {
    final resp = await _dio.get('/api/social_connect/inbox/$threadId');
    _checkStatus(resp);
    return InboxThread.fromJson(resp.data['data']);
  }

  /// Send a message in a thread
  Future<ChatMessage> sendMessage({
    required String threadId,
    required String body,
    required SocialPlatform platform,
    File? media,
  }) async {
    final data = FormData.fromMap({
      'thread_id': threadId,
      'body':      body,
      'platform':  platform.name,
      if (media != null)
        'media': await MultipartFile.fromFile(
            media.path, filename: media.path.split('/').last),
    });
    final resp = await _dio.post('/api/social_connect/inbox/send', data: data);
    _checkStatus(resp);
    return ChatMessage.fromJson(resp.data['data']);
  }

  // ─── Contacts ─────────────────────────────────────────────────────────────

  /// Returns de-duplicated contacts across all platforms.
  /// Odoo merges by email/phone so the same person on FB + LinkedIn
  /// appears as one contact.
  Future<List<UnifiedContact>> getContacts({
    String? search,
    SocialPlatform? platform,
    int page = 1,
    int limit = 50,
  }) async {
    final resp = await _dio.get('/api/social_connect/contacts', queryParameters: {
      if (search   != null) 'search':   search,
      if (platform != null) 'platform': platform.name,
      'page':  page,
      'limit': limit,
    });
    _checkStatus(resp);
    final list = resp.data['data'] as List<dynamic>;
    return list.map((e) => UnifiedContact.fromJson(e)).toList();
  }

  // ─── Admin ────────────────────────────────────────────────────────────────

  Future<List<UserProfile>> getAllUsers({int offset = 0, int limit = 20}) async {
    final resp = await _dio.get('/api/social_connect/users',
        queryParameters: {'offset': offset, 'limit': limit});
    _checkStatus(resp);
    final list = resp.data['data'] as List<dynamic>;
    return list.map((e) => UserProfile.fromJson(e)).toList();
  }

  Future<UserProfile> getUserDetail(int userId) async {
    final resp = await _dio.get('/api/social_connect/user/$userId');
    _checkStatus(resp);
    return UserProfile.fromJson(resp.data['data']);
  }

  // ─── Media ────────────────────────────────────────────────────────────────

  Future<String> uploadMedia({
    required File file, required bool isSecret,
    required int ownerId, required String mediaType,
  }) async {
    final formData = FormData.fromMap({
      'file':       await MultipartFile.fromFile(file.path, filename: file.path.split('/').last),
      'is_secret':  isSecret.toString(),
      'owner_id':   ownerId.toString(),
      'media_type': mediaType,
    });
    final resp = await _dio.post('/api/social_connect/media/upload', data: formData);
    _checkStatus(resp);
    return resp.data['data']['remote_url'] as String;
  }

  Future<List<MediaItem>> listUserMedia(int userId, {bool secretOnly = false}) async {
    final resp = await _dio.get('/api/social_connect/media/list',
        queryParameters: {'user_id': userId, 'secret_only': secretOnly});
    _checkStatus(resp);
    final list = resp.data['data'] as List<dynamic>;
    return list.map((e) => MediaItem.fromJson(e)).toList();
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  void _checkStatus(Response resp) {
    if (resp.statusCode == 303 || resp.statusCode == 401 || (resp.data is String && resp.data.toString().contains('<html'))) {
      throw Exception('Session expired or unauthorized. Please log in again.');
    }
    if (resp.data is! Map) {
      throw Exception('Invalid server response: expected JSON but got ${resp.data.runtimeType}');
    }
    if (resp.data['status'] != 'success') {
      throw Exception(resp.data['error'] ?? 'API error');
    }
  }

  Future<void> _saveUser(UserProfile user) async {
    await _storage.write(key: AppConfig.keyUser, value: user.toJsonString());
  }

  Future<UserProfile?> getStoredUser() async {
    final raw = await _storage.read(key: AppConfig.keyUser);
    if (raw == null) return null;
    return UserProfile.fromJsonString(raw);
  }

  Future<bool> isLoggedIn() async {
    final user    = await _storage.read(key: AppConfig.keyUser);
    final token   = await _storage.read(key: AppConfig.keyAccessToken);
    final session = await _storage.read(key: AppConfig.keySessionId);
    return user != null && (token != null || session != null);
  }
}

final apiService = ApiService();