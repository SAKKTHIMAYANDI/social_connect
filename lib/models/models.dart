// ── lib/models/models.dart ────────────────────────────────────────────────────
import 'dart:convert';

// ─── User ─────────────────────────────────────────────────────────────────────

class UserProfile {
  final int    id;
  final String name;
  final String email;
  final String phone;
  final String? avatarUrl;
  final bool   isAdmin;
  final DateTime? createdAt;
  final String? country;
  final String? city;
  final int    mediaCount;
  final int    secretCount;
  final List<SocialProfile> socialProfiles;

  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    this.avatarUrl,
    this.isAdmin = false,
    this.createdAt,
    this.country,
    this.city,
    this.mediaCount = 0,
    this.secretCount = 0,
    this.socialProfiles = const [],
  });

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
    id:             j['id'] as int,
    name:           j['name'] as String,
    email:          j['email'] ?? '',
    phone:          j['phone'] ?? '',
    avatarUrl:      j['avatar_url'],
    isAdmin:        j['is_admin'] == true,
    createdAt:      j['created_at'] != null ? DateTime.tryParse(j['created_at']) : null,
    country:        j['country'],
    city:           j['city'],
    mediaCount:     j['media_count'] ?? 0,
    secretCount:    j['secret_count'] ?? 0,
    socialProfiles: (j['social_profiles'] as List<dynamic>? ?? [])
        .map((e) => SocialProfile.fromJson(e)).toList(),
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'name': name, 'email': email, 'phone': phone,
    'avatar_url': avatarUrl, 'is_admin': isAdmin,
    'media_count': mediaCount, 'secret_count': secretCount,
  };

  String toJsonString() => jsonEncode(toJson());
  static UserProfile fromJsonString(String s) =>
      UserProfile.fromJson(jsonDecode(s));
}

// ─── Platform Enum ────────────────────────────────────────────────────────────

enum SocialPlatform { facebook, instagram, whatsapp, linkedin }

extension SocialPlatformX on SocialPlatform {
  String get label {
    switch (this) {
      case SocialPlatform.facebook:  return 'Facebook';
      case SocialPlatform.instagram: return 'Instagram';
      case SocialPlatform.whatsapp:  return 'WhatsApp';
      case SocialPlatform.linkedin:  return 'LinkedIn';
    }
  }

  int get brandColor {
    switch (this) {
      case SocialPlatform.facebook:  return 0xFF1877F2;
      case SocialPlatform.instagram: return 0xFFE1306C;
      case SocialPlatform.whatsapp:  return 0xFF25D366;
      case SocialPlatform.linkedin:  return 0xFF0A66C2;
    }
  }
}

// ─── Platform Connection ──────────────────────────────────────────────────────

/// Represents one connected platform account (stored after OAuth)
class PlatformConnection {
  final SocialPlatform platform;
  final bool           connected;
  final String?        handle;       // e.g. "@john.doe"
  final String?        displayName;  // real name from the platform
  final String?        avatarUrl;
  final DateTime?      connectedAt;
  final String?        accessToken;  // stored in FlutterSecureStorage, not persisted to server

  const PlatformConnection({
    required this.platform,
    required this.connected,
    this.handle,
    this.displayName,
    this.avatarUrl,
    this.connectedAt,
    this.accessToken,
  });

  factory PlatformConnection.fromJson(Map<String, dynamic> j) =>
      PlatformConnection(
        platform:    SocialPlatform.values.firstWhere(
            (e) => e.name == j['platform'], orElse: () => SocialPlatform.facebook),
        connected:   j['connected'] == true,
        handle:      j['handle'],
        displayName: j['display_name'],
        avatarUrl:   j['avatar_url'],
        connectedAt: j['connected_at'] != null
            ? DateTime.tryParse(j['connected_at'])
            : null,
      );

  PlatformConnection copyWith({bool? connected, String? handle,
      String? displayName, String? avatarUrl, String? accessToken}) =>
      PlatformConnection(
        platform:    platform,
        connected:   connected ?? this.connected,
        handle:      handle ?? this.handle,
        displayName: displayName ?? this.displayName,
        avatarUrl:   avatarUrl ?? this.avatarUrl,
        connectedAt: connectedAt,
        accessToken: accessToken ?? this.accessToken,
      );
}

// ─── Legacy alias (used in old Social tab) ────────────────────────────────────

class SocialProfile {
  final SocialPlatform platform;
  final bool           found;
  final String?        handle;
  final String?        url;
  final String?        profileName;

  const SocialProfile({
    required this.platform,
    required this.found,
    this.handle,
    this.url,
    this.profileName,
  });

  factory SocialProfile.fromJson(Map<String, dynamic> j) => SocialProfile(
    platform:    SocialPlatform.values.firstWhere(
        (e) => e.name == j['platform'], orElse: () => SocialPlatform.facebook),
    found:       j['found'] == true,
    handle:      j['handle'],
    url:         j['url'],
    profileName: j['profile_name'],
  );
}

// ─── Unified Feed ─────────────────────────────────────────────────────────────

enum PostType { text, photo, video, story, article }

class FeedPost {
  final String         id;
  final SocialPlatform platform;
  final String         authorName;
  final String?        authorAvatar;
  final String?        authorHandle;
  final String?        text;
  final List<String>   mediaUrls;   // images / video thumbnails
  final PostType       type;
  final int            likeCount;
  final int            commentCount;
  final bool           liked;
  final DateTime       postedAt;
  final String?        postUrl;     // deep link to open in native app

  const FeedPost({
    required this.id,
    required this.platform,
    required this.authorName,
    this.authorAvatar,
    this.authorHandle,
    this.text,
    this.mediaUrls = const [],
    this.type = PostType.text,
    this.likeCount = 0,
    this.commentCount = 0,
    this.liked = false,
    required this.postedAt,
    this.postUrl,
  });

  factory FeedPost.fromJson(Map<String, dynamic> j) => FeedPost(
    id:           j['id'] as String,
    platform:     SocialPlatform.values.firstWhere(
        (e) => e.name == j['platform'], orElse: () => SocialPlatform.facebook),
    authorName:   j['author_name'] ?? '',
    authorAvatar: j['author_avatar'],
    authorHandle: j['author_handle'],
    text:         j['text'],
    mediaUrls:    List<String>.from(j['media_urls'] ?? []),
    type:         PostType.values.firstWhere(
        (e) => e.name == (j['type'] ?? 'text'), orElse: () => PostType.text),
    likeCount:    j['like_count'] ?? 0,
    commentCount: j['comment_count'] ?? 0,
    liked:        j['liked'] == true,
    postedAt:     DateTime.tryParse(j['posted_at'] ?? '') ?? DateTime.now(),
    postUrl:      j['post_url'],
  );
}

// ─── Unified Inbox ────────────────────────────────────────────────────────────

class InboxThread {
  final String         id;
  final SocialPlatform platform;
  final String         participantName;
  final String?        participantAvatar;
  final String?        participantHandle;
  final String?        lastMessage;
  final DateTime?      lastMessageAt;
  final int            unreadCount;
  final bool           isGroup;
  final List<ChatMessage> messages;

  const InboxThread({
    required this.id,
    required this.platform,
    required this.participantName,
    this.participantAvatar,
    this.participantHandle,
    this.lastMessage,
    this.lastMessageAt,
    this.unreadCount = 0,
    this.isGroup = false,
    this.messages = const [],
  });

  factory InboxThread.fromJson(Map<String, dynamic> j) => InboxThread(
    id:                  j['id'] as String,
    platform:            SocialPlatform.values.firstWhere(
        (e) => e.name == j['platform'], orElse: () => SocialPlatform.whatsapp),
    participantName:     j['participant_name'] ?? '',
    participantAvatar:   j['participant_avatar'],
    participantHandle:   j['participant_handle'],
    lastMessage:         j['last_message'],
    lastMessageAt:       j['last_message_at'] != null
        ? DateTime.tryParse(j['last_message_at'])
        : null,
    unreadCount:         j['unread_count'] ?? 0,
    isGroup:             j['is_group'] == true,
    messages:            (j['messages'] as List<dynamic>? ?? [])
        .map((e) => ChatMessage.fromJson(e)).toList(),
  );
}

class ChatMessage {
  final String    id;
  final String    threadId;
  final String    body;
  final bool      fromMe;
  final DateTime  sentAt;
  final String?   mediaUrl;
  final bool      read;

  const ChatMessage({
    required this.id,
    required this.threadId,
    required this.body,
    required this.fromMe,
    required this.sentAt,
    this.mediaUrl,
    this.read = false,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id:       j['id'] as String,
    threadId: j['thread_id'] as String,
    body:     j['body'] ?? '',
    fromMe:   j['from_me'] == true,
    sentAt:   DateTime.tryParse(j['sent_at'] ?? '') ?? DateTime.now(),
    mediaUrl: j['media_url'],
    read:     j['read'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'thread_id': threadId, 'body': body,
    'from_me': fromMe, 'sent_at': sentAt.toIso8601String(),
    'media_url': mediaUrl, 'read': read,
  };
}

// ─── Contacts ─────────────────────────────────────────────────────────────────

class UnifiedContact {
  final String              id;
  final String              name;
  final String?             avatarUrl;
  final List<SocialPlatform> platforms;   // which platforms they're on
  final String?             email;
  final String?             phone;
  final String?             company;
  final String?             jobTitle;

  const UnifiedContact({
    required this.id,
    required this.name,
    this.avatarUrl,
    this.platforms = const [],
    this.email,
    this.phone,
    this.company,
    this.jobTitle,
  });

  factory UnifiedContact.fromJson(Map<String, dynamic> j) => UnifiedContact(
    id:        j['id'] as String,
    name:      j['name'] ?? '',
    avatarUrl: j['avatar_url'],
    platforms: (j['platforms'] as List<dynamic>? ?? [])
        .map((p) => SocialPlatform.values.firstWhere(
            (e) => e.name == p, orElse: () => SocialPlatform.facebook))
        .toList(),
    email:    j['email'],
    phone:    j['phone'],
    company:  j['company'],
    jobTitle: j['job_title'],
  );
}

// ─── Media ────────────────────────────────────────────────────────────────────

enum MediaType { image, video }

class MediaItem {
  final String    id;
  final String    localPath;
  final String?   remoteUrl;
  final MediaType type;
  final bool      isSecret;
  final DateTime  capturedAt;
  final int?      fileSizeBytes;
  final int?      ownerId;

  const MediaItem({
    required this.id,
    required this.localPath,
    this.remoteUrl,
    required this.type,
    required this.isSecret,
    required this.capturedAt,
    this.fileSizeBytes,
    this.ownerId,
  });

  factory MediaItem.fromJson(Map<String, dynamic> j) => MediaItem(
    id:            j['id'] as String,
    localPath:     j['local_path'] ?? '',
    remoteUrl:     j['remote_url'],
    type:          j['type'] == 'video' ? MediaType.video : MediaType.image,
    isSecret:      j['is_secret'] == true,
    capturedAt:    DateTime.tryParse(j['captured_at'] ?? '') ?? DateTime.now(),
    fileSizeBytes: j['file_size_bytes'],
    ownerId:       j['owner_id'],
  );

  Map<String, dynamic> toJson() => {
    'id': id, 'local_path': localPath, 'remote_url': remoteUrl,
    'type': type.name, 'is_secret': isSecret,
    'captured_at': capturedAt.toIso8601String(),
    'file_size_bytes': fileSizeBytes, 'owner_id': ownerId,
  };
}

// ─── Auth ─────────────────────────────────────────────────────────────────────

class DevicePermissions {
  final bool camera, photos, microphone, storage;
  const DevicePermissions({
    this.camera = false, this.photos = false,
    this.microphone = false, this.storage = false,
  });
  bool get allGranted => camera && photos && microphone && storage;
}

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthState {
  final AuthStatus   status;
  final UserProfile? user;
  final String?      error;

  const AuthState({required this.status, this.user, this.error});

  AuthState copyWith({AuthStatus? status, UserProfile? user, String? error}) =>
      AuthState(
        status: status ?? this.status,
        user:   user   ?? this.user,
        error:  error  ?? this.error,
      );
}