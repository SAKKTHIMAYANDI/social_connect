// ── lib/screens/user_detail_screen.dart ──────────────────────────────────────
//
// Admin-only screen: shows EVERYTHING about a specific user:
//   • Profile info (name, phone, email, location, joined date)
//   • Social platform presence
//   • Normal media gallery
//   • Secret vault media (admin privilege)
//   • Stats (media count, secret count, last active)
// ─────────────────────────────────────────────────────────────────────────────
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';

class UserDetailScreen extends ConsumerStatefulWidget {
  final int userId;
  const UserDetailScreen({super.key, required this.userId});

  @override
  ConsumerState<UserDetailScreen> createState() => _UserDetailScreenState();
}

class _UserDetailScreenState extends ConsumerState<UserDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  UserProfile? _user;
  List<PlatformConnection> _social = [];
  List<MediaItem> _media   = [];
  List<MediaItem> _secret  = [];
  bool _loadingProfile = true;
  bool _loadingMedia   = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _load();
  }

  @override
  void dispose() { _tabCtrl.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() => _loadingProfile = true);
    try {
      final user   = await apiService.getUserDetail(widget.userId);
      final social = await apiService.getPlatformConnections();
      setState(() { _user = user; _social = social; _loadingProfile = false; });
      _loadMedia(user.id);
    } catch (e) {
      setState(() => _loadingProfile = false);
    }
  }

  Future<void> _loadMedia(int userId) async {
    setState(() => _loadingMedia = true);
    try {
      final media  = await apiService.listUserMedia(userId);
      final secret = await apiService.listUserMedia(userId, secretOnly: true);
      setState(() { _media = media; _secret = secret; _loadingMedia = false; });
    } catch (_) {
      setState(() => _loadingMedia = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingProfile) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_user == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('User not found', style: TextStyle(color: Color(0xFFFC5C7D)))),
      );
    }

    final user = _user!;
    final initials = user.name.split(' ').take(2)
        .map((n) => n.isNotEmpty ? n[0].toUpperCase() : '').join();

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            backgroundColor: const Color(0xFF080810),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              onPressed: () => Navigator.pop(context),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Gradient background
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft, end: Alignment.bottomRight,
                        colors: [Color(0xFF7C5CFC), Color(0xFFFC5C7D)],
                      ),
                    ),
                  ),
                  // Overlay
                  Container(color: Colors.black.withOpacity(0.2)),

                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 80, 24, 20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          // Avatar
                          CircleAvatar(
                            radius: 36,
                            backgroundColor: Colors.white.withOpacity(0.2),
                            backgroundImage: user.avatarUrl != null
                                ? NetworkImage(user.avatarUrl!) as ImageProvider
                                : null,
                            child: user.avatarUrl == null
                                ? Text(initials, style: const TextStyle(
                                color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800))
                                : null,
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(user.name, style: GoogleFonts.outfit(
                              fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white,
                            )),
                            Text(user.phone.isNotEmpty ? user.phone : user.email,
                                style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 14)),
                            if (user.isAdmin)
                              Container(
                                margin: const EdgeInsets.only(top: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(100),
                                ),
                                child: const Text('Admin', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                              ),
                          ])),
                        ]),
                        const SizedBox(height: 16),
                        // Quick stats
                        Row(children: [
                          _QuickStat(value: '${user.mediaCount}',  label: 'Media'),
                          _QuickStat(value: '${user.secretCount}', label: 'Secret'),
                          _QuickStat(
                            value: user.createdAt != null
                                ? DateFormat('MMM yy').format(user.createdAt!)
                                : '-',
                            label: 'Joined',
                          ),
                          _QuickStat(
                            value: _social.where((s) => s.connected).length.toString(),
                            label: 'Platforms',
                          ),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            bottom: TabBar(
              controller: _tabCtrl,
              indicatorColor: const Color(0xFF7C5CFC),
              labelColor: const Color(0xFFF0F0FF),
              unselectedLabelColor: const Color(0xFF6B6B8A),
              labelStyle: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'Info'),
                Tab(text: 'Social'),
                Tab(text: 'Media'),
                Tab(text: 'Secret 🔒'),
              ],
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabCtrl,
          children: [
            _InfoTab(user: user),
            _SocialDetailTab(connections: _social),
            _MediaDetailTab(items: _media, loading: _loadingMedia, isSecret: false),
            _MediaDetailTab(items: _secret, loading: _loadingMedia, isSecret: true),
          ],
        ),
      ),
    );
  }
}

class _QuickStat extends StatelessWidget {
  final String value, label;
  const _QuickStat({required this.value, required this.label});
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(children: [
      Text(value, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
      Text(label, style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 10, fontWeight: FontWeight.w600)),
    ]),
  );
}

// ─── Info Tab ─────────────────────────────────────────────────────────────────

class _InfoTab extends StatelessWidget {
  final UserProfile user;
  const _InfoTab({required this.user});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _Section(title: 'Personal Information', children: [
          _DetailRow(icon: Icons.badge_rounded,        label: 'Full Name',   value: user.name),
          _DetailRow(icon: Icons.phone_rounded,        label: 'Phone',       value: user.phone.isNotEmpty ? user.phone : '-'),
          _DetailRow(icon: Icons.email_rounded,        label: 'Email',       value: user.email.isNotEmpty ? user.email : '-'),
          if (user.country != null)
            _DetailRow(icon: Icons.location_on_rounded, label: 'Location',  value: '${user.city ?? ''}, ${user.country}'),
          if (user.createdAt != null)
            _DetailRow(icon: Icons.calendar_today_rounded, label: 'Joined', value: DateFormat('d MMM yyyy').format(user.createdAt!)),
          _DetailRow(icon: Icons.fingerprint_rounded,  label: 'User ID',    value: '#${user.id}'),
        ]),
        const SizedBox(height: 20),
        _Section(title: 'Activity Summary', children: [
          _DetailRow(icon: Icons.photo_library_rounded, label: 'Media Files',   value: '${user.mediaCount} files'),
          _DetailRow(icon: Icons.lock_rounded,          label: 'Secret Files',  value: '${user.secretCount} encrypted'),
          _DetailRow(icon: Icons.admin_panel_settings_rounded, label: 'Role',   value: user.isAdmin ? 'Administrator' : 'User'),
        ]),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final String title; final List<Widget> children;
  const _Section({required this.title, required this.children});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(
        fontSize: 13, fontWeight: FontWeight.w700,
        color: Color(0xFF7C5CFC), letterSpacing: 0.8,
      )),
      const SizedBox(height: 12),
      Container(
        decoration: BoxDecoration(
          color: const Color(0xFF13131A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x12FFFFFF)),
        ),
        child: Column(children: children.indexed.map((e) {
          final (i, child) = e;
          return Column(children: [
            child,
            if (i < children.length - 1)
              const Divider(height: 1, color: Color(0x12FFFFFF), indent: 52),
          ]);
        }).toList()),
      ),
    ],
  );
}

class _DetailRow extends StatelessWidget {
  final IconData icon; final String label, value;
  const _DetailRow({required this.icon, required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Row(children: [
      Icon(icon, size: 18, color: const Color(0xFF7C5CFC)),
      const SizedBox(width: 14),
      Text(label, style: const TextStyle(color: Color(0xFF6B6B8A), fontSize: 13, fontWeight: FontWeight.w500)),
      const Spacer(),
      Flexible(child: Text(
        value,
        textAlign: TextAlign.right,
        style: const TextStyle(color: Color(0xFFF0F0FF), fontSize: 14, fontWeight: FontWeight.w600),
      )),
    ]),
  );
}

// ─── Social Detail Tab ────────────────────────────────────────────────────────

class _SocialDetailTab extends StatelessWidget {
  final List<PlatformConnection> connections;
  const _SocialDetailTab({required this.connections});

  static const _platformMeta = {
    SocialPlatform.facebook:  {'name': 'Facebook',  'color': Color(0xFF1877F2), 'icon': Icons.facebook_rounded},
    SocialPlatform.instagram: {'name': 'Instagram', 'color': Color(0xFFE1306C), 'icon': Icons.camera_alt_rounded},
    SocialPlatform.whatsapp:  {'name': 'WhatsApp',  'color': Color(0xFF25D366), 'icon': Icons.chat_rounded},
    SocialPlatform.linkedin:  {'name': 'LinkedIn',  'color': Color(0xFF0A66C2), 'icon': Icons.work_rounded},
  };

  List<PlatformConnection> get _allPlatforms {
    return SocialPlatform.values.map((p) => connections.firstWhere(
          (c) => c.platform == p,
      orElse: () => PlatformConnection(platform: p, connected: false),
    )).toList();
  }

  @override
  Widget build(BuildContext context) {
    final all = _allPlatforms;
    final connectedCount = all.where((c) => c.connected).length;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C27),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x12FFFFFF)),
          ),
          child: Row(children: [
            const Icon(Icons.hub_rounded, color: Color(0xFF7C5CFC), size: 20),
            const SizedBox(width: 10),
            Text('$connectedCount of ${all.length} platforms connected',
                style: const TextStyle(color: Color(0xFF6B6B8A), fontSize: 13)),
          ]),
        ),
        ...all.map((conn) {
          final meta  = _platformMeta[conn.platform];
          final color = meta?['color'] as Color? ?? const Color(0xFF7C5CFC);
          final icon  = meta?['icon'] as IconData? ?? Icons.person_rounded;
          final name  = meta?['name'] as String? ?? conn.platform.label;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF13131A),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: conn.connected ? color.withOpacity(0.3) : const Color(0x12FFFFFF)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFFF0F0FF))),
                  if (conn.displayName != null)
                    Text(conn.displayName!, style: const TextStyle(fontSize: 13, color: Color(0xFF6B6B8A))),
                ])),
                _StatusBadge(connected: conn.connected),
              ]),
              if (conn.connected && conn.handle != null) ...[
                const SizedBox(height: 14),
                const Divider(height: 1, color: Color(0x12FFFFFF)),
                const SizedBox(height: 14),
                Row(children: [
                  const Icon(Icons.alternate_email_rounded, size: 14, color: Color(0xFF6B6B8A)),
                  const SizedBox(width: 6),
                  Text(conn.handle!, style: const TextStyle(color: Color(0xFF6B6B8A), fontSize: 13)),
                ]),
              ],
            ]),
          );
        }),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final bool connected;
  const _StatusBadge({required this.connected});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: connected ? const Color(0xFF25D366).withOpacity(0.12) : const Color(0xFF6B6B8A).withOpacity(0.1),
      borderRadius: BorderRadius.circular(100),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 6, height: 6,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: connected ? const Color(0xFF25D366) : const Color(0xFF6B6B8A),
        ),
      ),
      const SizedBox(width: 6),
      Text(connected ? 'Connected' : 'Not connected',
          style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w700,
            color: connected ? const Color(0xFF25D366) : const Color(0xFF6B6B8A),
          )),
    ]),
  );
}

// ─── Media Detail Tab ─────────────────────────────────────────────────────────

class _MediaDetailTab extends StatelessWidget {
  final List<MediaItem> items;
  final bool loading;
  final bool isSecret;

  const _MediaDetailTab({required this.items, required this.loading, required this.isSecret});

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (items.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(isSecret ? Icons.lock_rounded : Icons.photo_library_rounded,
              size: 52, color: const Color(0xFF6B6B8A)),
          const SizedBox(height: 12),
          Text(isSecret ? 'No secret files' : 'No media files',
              style: const TextStyle(color: Color(0xFF6B6B8A), fontSize: 15)),
        ]),
      );
    }

    return CustomScrollView(
      slivers: [
        if (isSecret)
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFC5C7D).withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFC5C7D).withOpacity(0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.security_rounded, color: Color(0xFFFC5C7D), size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  'Admin view: ${items.length} encrypted file(s)',
                  style: const TextStyle(color: Color(0xFF6B6B8A), fontSize: 13),
                )),
              ]),
            ),
          ),

        SliverPadding(
          padding: const EdgeInsets.all(12),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4,
            ),
            delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _MediaThumb(item: items[i]),
              childCount: items.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _MediaThumb extends StatelessWidget {
  final MediaItem item;
  const _MediaThumb({required this.item});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showDetail(context),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1C1C27),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(fit: StackFit.expand, children: [
          if (item.remoteUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(item.remoteUrl!, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _PlaceholderThumb(item: item)),
            )
          else
            _PlaceholderThumb(item: item),

          if (item.isSecret)
            Positioned(
              top: 4, right: 4,
              child: Container(
                width: 18, height: 18,
                decoration: BoxDecoration(
                  color: const Color(0xFFFC5C7D),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Icon(Icons.lock_rounded, color: Colors.white, size: 11),
              ),
            ),

          if (item.type == MediaType.video)
            const Positioned(
              bottom: 4, right: 4,
              child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 20),
            ),
        ]),
      ),
    );
  }

  void _showDetail(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF13131A),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(item.type == MediaType.video ? Icons.videocam_rounded : Icons.image_rounded,
                color: const Color(0xFF7C5CFC), size: 20),
            const SizedBox(width: 8),
            Text(item.type == MediaType.video ? 'Video File' : 'Image File',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFFF0F0FF))),
            const Spacer(),
            if (item.isSecret)
              const _Encrypted(),
          ]),
          const SizedBox(height: 20),
          _DetailRow(icon: Icons.calendar_today_rounded, label: 'Captured', value: DateFormat('d MMM yyyy, HH:mm').format(item.capturedAt)),
          if (item.fileSizeBytes != null)
            _DetailRow(icon: Icons.storage_rounded, label: 'Size',
                value: '${(item.fileSizeBytes! / 1024).toStringAsFixed(1)} KB'),
          _DetailRow(icon: Icons.key_rounded, label: 'ID', value: item.id.substring(0, 8)),
        ]),
      ),
    );
  }
}

class _PlaceholderThumb extends StatelessWidget {
  final MediaItem item;
  const _PlaceholderThumb({required this.item});
  @override
  Widget build(BuildContext context) => Center(
    child: Icon(
      item.isSecret
          ? Icons.lock_rounded
          : (item.type == MediaType.video ? Icons.videocam_rounded : Icons.image_rounded),
      color: const Color(0xFF6B6B8A), size: 28,
    ),
  );
}

class _Encrypted extends StatelessWidget {
  const _Encrypted();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFFC5C7D).withOpacity(0.12),
      borderRadius: BorderRadius.circular(100),
    ),
    child: const Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.lock_rounded, color: Color(0xFFFC5C7D), size: 12),
      SizedBox(width: 4),
      Text('Encrypted', style: TextStyle(color: Color(0xFFFC5C7D), fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );
}