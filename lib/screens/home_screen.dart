// ── lib/screens/home_screen.dart ─────────────────────────────────────────────
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:url_launcher/url_launcher.dart';
import '../constants.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/social_auth_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ROOT SHELL
// ─────────────────────────────────────────────────────────────────────────────

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _navIndex = 0;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;

    final tabs = [
      const _ConnectTab(),
      const _FeedTab(),
      const _InboxTab(),
      const _ContactsTab(),
      if (user?.isAdmin == true) const _AdminTab(),
      const _ProfileTab(),
    ];

    return Scaffold(
      body: IndexedStack(index: _navIndex, children: tabs),
      bottomNavigationBar: _BottomNav(
        index:   _navIndex,
        isAdmin: user?.isAdmin == true,
        onTap:   (i) => setState(() => _navIndex = i),
      ),
    );
  }
}

// ─── Bottom Nav ───────────────────────────────────────────────────────────────

class _BottomNav extends StatelessWidget {
  final int index;
  final bool isAdmin;
  final void Function(int) onTap;
  const _BottomNav({required this.index, required this.isAdmin, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final items = [
      const BottomNavigationBarItem(icon: Icon(Icons.hub_rounded),          label: 'Connect'),
      const BottomNavigationBarItem(icon: Icon(Icons.dynamic_feed_rounded),  label: 'Feed'),
      const BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_rounded),   label: 'Inbox'),
      const BottomNavigationBarItem(icon: Icon(Icons.people_alt_rounded),    label: 'Contacts'),
      if (isAdmin)
        const BottomNavigationBarItem(icon: Icon(Icons.admin_panel_settings_rounded), label: 'Admin'),
      const BottomNavigationBarItem(icon: Icon(Icons.person_rounded),        label: 'Profile'),
    ];
    return BottomNavigationBar(
      currentIndex: index, onTap: onTap,
      backgroundColor: const Color(AppColors.surface),
      selectedItemColor: const Color(AppColors.accent),
      unselectedItemColor: const Color(AppColors.textMuted),
      type: BottomNavigationBarType.fixed,
      selectedLabelStyle:   GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 11),
      unselectedLabelStyle: GoogleFonts.outfit(fontSize: 11),
      items: items,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1 – CONNECT (Platform Connections)
// ─────────────────────────────────────────────────────────────────────────────

class _ConnectTab extends ConsumerWidget {
  const _ConnectTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectionsAsync = ref.watch(connectionsProvider);

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: const Color(AppColors.bg),
          title: Text('Social Connect', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Color(AppColors.accent)),
              onPressed: () => ref.read(connectionsProvider.notifier).load(),
            ),
          ],
        ),

        // Header card
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  const Color(AppColors.accent).withOpacity(0.15),
                  const Color(AppColors.accent2).withOpacity(0.10),
                ]),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(AppColors.accent).withOpacity(0.3)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Connect your accounts', style: GoogleFonts.outfit(
                  fontSize: 18, fontWeight: FontWeight.w800, color: const Color(AppColors.text),
                )),
                const SizedBox(height: 6),
                Text(
                  'Log in once per platform. Your feed, inbox, and contacts will all appear in this app automatically.',
                  style: TextStyle(color: const Color(AppColors.textMuted), fontSize: 13, height: 1.5),
                ),
              ]),
            ),
          ),
        ),

        // Platform cards
        connectionsAsync.when(
          loading: () => const SliverFillRemaining(
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: _ErrorCard(message: e.toString()),
            ),
          ),
          data: (connections) {
            // Ensure all 4 platforms always show, even if not yet connected
            final allPlatforms = SocialPlatform.values;
            final items = allPlatforms.map((p) {
              return connections.firstWhere(
                (c) => c.platform == p,
                orElse: () => PlatformConnection(platform: p, connected: false),
              );
            }).toList();

            return SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _PlatformCard(
                      connection: items[i],
                      onConnect: () => _handleConnect(context, ref, items[i].platform),
                      onDisconnect: () => _handleDisconnect(ref, items[i].platform),
                    ),
                  ),
                  childCount: items.length,
                ),
              ),
            );
          },
        ),

        // Setup guide
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            child: _SetupGuideCard(),
          ),
        ),
      ],
    );
  }

  Future<void> _handleConnect(
      BuildContext ctx, WidgetRef ref, SocialPlatform platform) async {
    PlatformConnection? conn;

    switch (platform) {
      case SocialPlatform.facebook:
        conn = await socialAuthService.connectFacebook();
        break;
      case SocialPlatform.instagram:
        conn = await socialAuthService.connectInstagram();
        break;
      case SocialPlatform.linkedin:
        conn = await socialAuthService.connectLinkedIn(ctx);
        break;
      case SocialPlatform.whatsapp:
        // Show dialog to enter phone number
        final phone = await _showPhoneDialog(ctx);
        if (phone != null && phone.isNotEmpty) {
          conn = await socialAuthService.connectWhatsApp(phone);
        }
        break;
    }

    if (conn != null) {
      ref.read(connectionsProvider.notifier).updateConnection(conn);
      // Refresh feed/inbox now that a new platform is connected
      ref.invalidate(feedProvider);
      ref.invalidate(inboxProvider);
      ref.invalidate(contactsProvider);
    }
  }

  Future<void> _handleDisconnect(WidgetRef ref, SocialPlatform platform) async {
    await socialAuthService.disconnect(platform);
    ref.read(connectionsProvider.notifier).removeConnection(platform);
    ref.invalidate(feedProvider);
    ref.invalidate(inboxProvider);
  }

  Future<String?> _showPhoneDialog(BuildContext ctx) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: ctx,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(AppColors.surface),
        title: const Text('Connect WhatsApp'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            'Enter your WhatsApp Business number in international format (e.g. +230 5XXX XXXX)',
            style: TextStyle(color: const Color(AppColors.textMuted), fontSize: 13),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(hintText: '+230 5000 0000'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  }
}

class _PlatformCard extends StatelessWidget {
  final PlatformConnection connection;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;
  const _PlatformCard({required this.connection, required this.onConnect, required this.onDisconnect});

  @override
  Widget build(BuildContext context) {
    final color = Color(connection.platform.brandColor);
    final connected = connection.connected;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(AppColors.surface),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: connected ? color.withOpacity(0.4) : const Color(AppColors.border),
          width: connected ? 1.5 : 1,
        ),
      ),
      child: Row(children: [
        // Platform icon circle
        Container(
          width: 52, height: 52,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _PlatformIcon(platform: connection.platform, size: 28),
        ),
        const SizedBox(width: 16),

        // Info
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(connection.platform.label,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(AppColors.text))),
            if (connected && connection.displayName != null)
              Text(connection.displayName!,
                  style: const TextStyle(fontSize: 13, color: Color(AppColors.textMuted)))
            else if (connected && connection.handle != null)
              Text(connection.handle!,
                  style: const TextStyle(fontSize: 13, color: Color(AppColors.textMuted)))
            else
              Text(_platformHint(connection.platform),
                  style: const TextStyle(fontSize: 12, color: Color(AppColors.textMuted))),
          ]),
        ),

        // Action button
        if (connected)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(AppColors.success).withOpacity(0.12),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.check_circle_rounded,
                    color: Color(AppColors.success), size: 14),
                const SizedBox(width: 4),
                const Text('Connected',
                    style: TextStyle(color: Color(AppColors.success),
                        fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onDisconnect,
              child: const Icon(Icons.link_off_rounded,
                  color: Color(AppColors.textMuted), size: 20),
            ),
          ])
        else
          ElevatedButton(
            onPressed: onConnect,
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              minimumSize: const Size(80, 36),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              textStyle: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            child: const Text('Connect'),
          ),
      ]),
    );
  }

  String _platformHint(SocialPlatform p) {
    switch (p) {
      case SocialPlatform.facebook:  return 'See your feed, send Messenger messages';
      case SocialPlatform.instagram: return 'View photos, manage DMs';
      case SocialPlatform.whatsapp:  return 'Send & receive WhatsApp messages';
      case SocialPlatform.linkedin:  return 'View connections, share articles';
    }
  }
}

class _SetupGuideCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(AppColors.surface),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(AppColors.border)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.info_outline_rounded, color: Color(AppColors.accent), size: 18),
          SizedBox(width: 8),
          Text('First-time setup', style: TextStyle(
              color: Color(AppColors.text), fontWeight: FontWeight.w700, fontSize: 14)),
        ]),
        const SizedBox(height: 12),
        _GuideStep(n: '1', text: 'Developer keys are set in lib/constants.dart'),
        _GuideStep(n: '2', text: 'Facebook & Instagram share one Meta App'),
        _GuideStep(n: '3', text: 'WhatsApp needs a Business phone number'),
        _GuideStep(n: '4', text: 'LinkedIn requires App Review for messaging'),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () async {
            final uri = Uri.parse('https://developers.facebook.com');
            if (await canLaunchUrl(uri)) launchUrl(uri);
          },
          child: const Text('Open Meta Developer Console →',
              style: TextStyle(color: Color(AppColors.accent),
                  fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}

class _GuideStep extends StatelessWidget {
  final String n, text;
  const _GuideStep({required this.n, required this.text});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 20, height: 20,
        decoration: BoxDecoration(
          color: const Color(AppColors.accent).withOpacity(0.15),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Text(n, style: const TextStyle(
            color: Color(AppColors.accent), fontSize: 11, fontWeight: FontWeight.w700)),
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(text, style: const TextStyle(
          color: Color(AppColors.textMuted), fontSize: 13))),
    ]),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2 – UNIFIED FEED
// ─────────────────────────────────────────────────────────────────────────────

class _FeedTab extends ConsumerStatefulWidget {
  const _FeedTab();
  @override
  ConsumerState<_FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends ConsumerState<_FeedTab> {
  SocialPlatform? _filter; // null = All

  @override
  Widget build(BuildContext context) {
    final platforms = _filter == null ? <SocialPlatform>[] : [_filter!];
    final feedAsync = ref.watch(feedProvider(platforms));

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: const Color(AppColors.bg),
          title: Text('Feed', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
          actions: [
            IconButton(
              icon: const Icon(Icons.edit_square, color: Color(AppColors.accent)),
              tooltip: 'New post',
              onPressed: () => _showComposer(context),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(52),
            child: _PlatformFilterBar(
              selected: _filter,
              onSelect: (p) => setState(() => _filter = p),
            ),
          ),
        ),

        feedAsync.when(
          loading: () => SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, __) => const _FeedPostSkeleton(),
              childCount: 5,
            ),
          ),
          error: (e, _) => SliverToBoxAdapter(
            child: Padding(padding: const EdgeInsets.all(24),
                child: _ErrorCard(message: e.toString())),
          ),
          data: (posts) {
            if (posts.isEmpty) {
              return const SliverFillRemaining(child: _EmptyFeed());
            }
            return SliverPadding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _FeedPostCard(post: posts[i]),
                  childCount: posts.length,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  void _showComposer(BuildContext ctx) {
    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: const Color(AppColors.surface),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _PostComposer(),
    );
  }
}

class _PlatformFilterBar extends StatelessWidget {
  final SocialPlatform? selected;
  final void Function(SocialPlatform?) onSelect;
  const _PlatformFilterBar({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final options = <SocialPlatform?>[null, ...SocialPlatform.values];
    return SizedBox(
      height: 48,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final p = options[i];
          final active = p == selected;
          final color = p != null ? Color(p.brandColor) : const Color(AppColors.accent);
          return GestureDetector(
            onTap: () => onSelect(active ? null : p),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: active ? color.withOpacity(0.2) : const Color(AppColors.surface2),
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: active ? color : const Color(AppColors.border)),
              ),
              child: Row(children: [
                if (p != null) ...[
                  _PlatformIcon(platform: p, size: 14),
                  const SizedBox(width: 6),
                ],
                Text(
                  p?.label ?? 'All',
                  style: TextStyle(
                    color: active ? color : const Color(AppColors.textMuted),
                    fontSize: 13, fontWeight: FontWeight.w600,
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _FeedPostCard extends StatefulWidget {
  final FeedPost post;
  const _FeedPostCard({required this.post});
  @override
  State<_FeedPostCard> createState() => _FeedPostCardState();
}

class _FeedPostCardState extends State<_FeedPostCard> {
  late bool _liked;
  late int  _likes;

  @override
  void initState() {
    super.initState();
    _liked = widget.post.liked;
    _likes = widget.post.likeCount;
  }

  @override
  Widget build(BuildContext context) {
    final post  = widget.post;
    final color = Color(post.platform.brandColor);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(
        color: const Color(AppColors.surface),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(AppColors.border)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(children: [
            // Author avatar
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: post.authorAvatar != null
                  ? ClipOval(child: Image.network(post.authorAvatar!, fit: BoxFit.cover))
                  : Center(child: _PlatformIcon(platform: post.platform, size: 18)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(post.authorName,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Color(AppColors.text))),
                Row(children: [
                  _PlatformIcon(platform: post.platform, size: 12),
                  const SizedBox(width: 4),
                  Text(post.platform.label,
                      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
                  const Text(' · ', style: TextStyle(color: Color(AppColors.textMuted))),
                  Text(timeago.format(post.postedAt),
                      style: const TextStyle(color: Color(AppColors.textMuted), fontSize: 11)),
                ]),
              ]),
            ),
            // Open in native app
            if (post.postUrl != null)
              GestureDetector(
                onTap: () => launchUrl(Uri.parse(post.postUrl!),
                    mode: LaunchMode.externalApplication),
                child: const Icon(Icons.open_in_new_rounded,
                    color: Color(AppColors.textMuted), size: 18),
              ),
          ]),
        ),

        // Text
        if (post.text != null && post.text!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(post.text!,
                style: const TextStyle(color: Color(AppColors.text), height: 1.5)),
          ),

        // Media
        if (post.mediaUrls.isNotEmpty)
          ClipRRect(
            borderRadius: const BorderRadius.vertical(bottom: Radius.zero),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(post.mediaUrls.first, fit: BoxFit.cover),
            ),
          ),

        // Actions
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(children: [
            _PostAction(
              icon: _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              label: '$_likes',
              color: _liked ? Colors.red : const Color(AppColors.textMuted),
              onTap: () {
                setState(() { _liked = !_liked; _likes += _liked ? 1 : -1; });
                apiService.likePost(post.id, post.platform, _liked);
              },
            ),
            _PostAction(
              icon: Icons.chat_bubble_outline_rounded,
              label: '${post.commentCount}',
              onTap: () {},
            ),
            const Spacer(),
            _PostAction(
              icon: Icons.share_rounded,
              label: 'Share',
              onTap: () {},
            ),
          ]),
        ),
      ]),
    );
  }
}

class _PostAction extends StatelessWidget {
  final IconData icon; final String label;
  final Color? color; final VoidCallback onTap;
  const _PostAction({required this.icon, required this.label,
      this.color, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(children: [
        Icon(icon, size: 18, color: color ?? const Color(AppColors.textMuted)),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(
            color: color ?? const Color(AppColors.textMuted),
            fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    ),
  );
}

class _FeedPostSkeleton extends StatelessWidget {
  const _FeedPostSkeleton();
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(AppColors.surface),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        _Shimmer(width: 40, height: 40, radius: 20),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Shimmer(width: 120, height: 12),
          const SizedBox(height: 6),
          _Shimmer(width: 80, height: 10),
        ]),
      ]),
      const SizedBox(height: 12),
      _Shimmer(width: double.infinity, height: 14),
      const SizedBox(height: 6),
      _Shimmer(width: 200, height: 14),
      const SizedBox(height: 12),
      _Shimmer(width: double.infinity, height: 160, radius: 12),
    ]),
  );
}

class _Shimmer extends StatelessWidget {
  final double width, height; final double radius;
  const _Shimmer({required this.width, required this.height, this.radius = 6});
  @override
  Widget build(BuildContext context) => Container(
    width: width, height: height,
    decoration: BoxDecoration(
      color: const Color(AppColors.surface2),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

class _EmptyFeed extends StatelessWidget {
  const _EmptyFeed();
  @override
  Widget build(BuildContext context) => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Icon(Icons.dynamic_feed_rounded, size: 64, color: Color(AppColors.textMuted)),
      const SizedBox(height: 16),
      Text('No posts yet', style: GoogleFonts.outfit(
          fontSize: 20, fontWeight: FontWeight.w700, color: const Color(AppColors.text))),
      const SizedBox(height: 8),
      const Text('Connect your platforms in the Connect tab',
          style: TextStyle(color: Color(AppColors.textMuted))),
    ]),
  );
}

class _PostComposer extends ConsumerStatefulWidget {
  const _PostComposer();
  @override
  ConsumerState<_PostComposer> createState() => _PostComposerState();
}

class _PostComposerState extends ConsumerState<_PostComposer> {
  final _ctrl = TextEditingController();
  final Set<SocialPlatform> _selected = {};
  bool _posting = false;

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(connectionsProvider).valueOrNull ?? [];
    final connected = connections.where((c) => c.connected).map((c) => c.platform).toList();

    return Padding(
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Handle
        Container(width: 40, height: 4,
            decoration: BoxDecoration(color: const Color(AppColors.border),
                borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 16),
        Text('New Post', style: GoogleFonts.outfit(
            fontSize: 18, fontWeight: FontWeight.w800, color: const Color(AppColors.text))),
        const SizedBox(height: 16),
        TextField(
          controller: _ctrl, maxLines: 4, autofocus: true,
          decoration: const InputDecoration(
            hintText: "What's on your mind?",
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        // Platform selector
        Text('Post to:', style: TextStyle(color: const Color(AppColors.textMuted), fontSize: 13)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8, runSpacing: 8,
          children: connected.map((p) {
            final on = _selected.contains(p);
            final color = Color(p.brandColor);
            return FilterChip(
              selected: on,
              label: Row(mainAxisSize: MainAxisSize.min, children: [
                _PlatformIcon(platform: p, size: 14),
                const SizedBox(width: 6),
                Text(p.label),
              ]),
              onSelected: (_) => setState(() => on ? _selected.remove(p) : _selected.add(p)),
              selectedColor: color.withOpacity(0.2),
              checkmarkColor: color,
              side: BorderSide(color: on ? color : const Color(AppColors.border)),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: (_posting || _selected.isEmpty) ? null : _post,
          child: _posting
              ? const SizedBox(width: 20, height: 20,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Text('Post'),
        ),
      ]),
    );
  }

  Future<void> _post() async {
    setState(() => _posting = true);
    try {
      await apiService.createPost(
          text: _ctrl.text, platforms: _selected.toList());
      if (mounted) {
        Navigator.pop(context);
        ref.invalidate(feedProvider);
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 3 – UNIFIED INBOX
// ─────────────────────────────────────────────────────────────────────────────

class _InboxTab extends ConsumerStatefulWidget {
  const _InboxTab();
  @override
  ConsumerState<_InboxTab> createState() => _InboxTabState();
}

class _InboxTabState extends ConsumerState<_InboxTab> {
  SocialPlatform? _filter;

  @override
  Widget build(BuildContext context) {
    final platforms = _filter == null ? <SocialPlatform>[] : [_filter!];
    final inboxAsync = ref.watch(inboxProvider(platforms));

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: const Color(AppColors.bg),
          title: Text('Inbox', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(52),
            child: _PlatformFilterBar(
              selected: _filter,
              onSelect: (p) => setState(() => _filter = p),
            ),
          ),
        ),

        inboxAsync.when(
          loading: () => SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, __) => const _ThreadSkeleton(),
              childCount: 8,
            ),
          ),
          error: (e, _) => SliverToBoxAdapter(
            child: Padding(padding: const EdgeInsets.all(24),
                child: _ErrorCard(message: e.toString())),
          ),
          data: (threads) {
            if (threads.isEmpty) return const SliverFillRemaining(child: _EmptyInbox());
            return SliverPadding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _ThreadTile(thread: threads[i]),
                  childCount: threads.length,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ThreadTile extends StatelessWidget {
  final InboxThread thread;
  const _ThreadTile({required this.thread});

  @override
  Widget build(BuildContext context) {
    final color = Color(thread.platform.brandColor);
    final hasUnread = thread.unreadCount > 0;

    return GestureDetector(
      onTap: () => context.push('/chat/${thread.id}?platform=${thread.platform.name}'),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 2),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: hasUnread
              ? color.withOpacity(0.05)
              : const Color(AppColors.surface),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: hasUnread ? color.withOpacity(0.2) : const Color(AppColors.border),
          ),
        ),
        child: Row(children: [
          // Avatar with platform badge
          Stack(children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: thread.participantAvatar != null
                  ? ClipOval(child: Image.network(thread.participantAvatar!, fit: BoxFit.cover))
                  : Center(child: Text(
                      thread.participantName.isNotEmpty
                          ? thread.participantName[0].toUpperCase()
                          : '?',
                      style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w800),
                    )),
            ),
            Positioned(
              bottom: 0, right: 0,
              child: Container(
                width: 18, height: 18,
                decoration: BoxDecoration(
                  color: color, shape: BoxShape.circle,
                  border: Border.all(color: const Color(AppColors.bg), width: 1.5),
                ),
                child: _PlatformIcon(platform: thread.platform, size: 10, color: Colors.white),
              ),
            ),
          ]),
          const SizedBox(width: 14),

          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(
                thread.participantName,
                style: TextStyle(
                  color: const Color(AppColors.text),
                  fontSize: 15,
                  fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w600,
                ),
                maxLines: 1, overflow: TextOverflow.ellipsis,
              )),
              if (thread.lastMessageAt != null)
                Text(
                  timeago.format(thread.lastMessageAt!),
                  style: TextStyle(
                    color: hasUnread ? color : const Color(AppColors.textMuted),
                    fontSize: 11,
                    fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(child: Text(
                thread.lastMessage ?? '',
                style: TextStyle(
                  color: hasUnread ? const Color(AppColors.text) : const Color(AppColors.textMuted),
                  fontSize: 13,
                ),
                maxLines: 1, overflow: TextOverflow.ellipsis,
              )),
              if (hasUnread)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(100)),
                  child: Text('${thread.unreadCount}',
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
            ]),
          ])),
        ]),
      ),
    );
  }
}

class _ThreadSkeleton extends StatelessWidget {
  const _ThreadSkeleton();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
    child: Row(children: [
      _Shimmer(width: 48, height: 48, radius: 24),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Shimmer(width: 140, height: 12),
        const SizedBox(height: 6),
        _Shimmer(width: 200, height: 10),
      ])),
    ]),
  );
}

class _EmptyInbox extends StatelessWidget {
  const _EmptyInbox();
  @override
  Widget build(BuildContext context) => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const Icon(Icons.chat_bubble_outline_rounded, size: 64, color: Color(AppColors.textMuted)),
      const SizedBox(height: 16),
      Text('No messages', style: GoogleFonts.outfit(
          fontSize: 20, fontWeight: FontWeight.w700, color: const Color(AppColors.text))),
      const SizedBox(height: 8),
      const Text('Your WhatsApp, Messenger & LinkedIn\nmessages appear here',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(AppColors.textMuted))),
    ]),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 4 – CONTACTS
// ─────────────────────────────────────────────────────────────────────────────

class _ContactsTab extends ConsumerStatefulWidget {
  const _ContactsTab();
  @override
  ConsumerState<_ContactsTab> createState() => _ContactsTabState();
}

class _ContactsTabState extends ConsumerState<_ContactsTab> {
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final contactsAsync = ref.watch(contactsProvider(_search));

    return CustomScrollView(
      slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: const Color(AppColors.bg),
          title: Text('Contacts', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  hintText: 'Search contacts…',
                  prefixIcon: const Icon(Icons.search_rounded, color: Color(AppColors.textMuted)),
                  suffixIcon: _search.isNotEmpty
                      ? GestureDetector(
                          onTap: () { _searchCtrl.clear(); setState(() => _search = ''); },
                          child: const Icon(Icons.clear_rounded, color: Color(AppColors.textMuted)),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),

        contactsAsync.when(
          loading: () => SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, __) => const _ContactSkeleton(),
              childCount: 10,
            ),
          ),
          error: (e, _) => SliverToBoxAdapter(
            child: Padding(padding: const EdgeInsets.all(24),
                child: _ErrorCard(message: e.toString())),
          ),
          data: (contacts) {
            if (contacts.isEmpty) {
              return SliverFillRemaining(
                child: Center(
                  child: Text(
                    _search.isNotEmpty ? 'No contacts found for "$_search"' : 'No contacts yet',
                    style: const TextStyle(color: Color(AppColors.textMuted)),
                  ),
                ),
              );
            }
            return SliverPadding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (ctx, i) => _ContactCard(contact: contacts[i]),
                  childCount: contacts.length,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ContactCard extends StatelessWidget {
  final UnifiedContact contact;
  const _ContactCard({required this.contact});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(AppColors.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(AppColors.border)),
      ),
      child: Row(children: [
        // Avatar
        Container(
          width: 48, height: 48,
          decoration: const BoxDecoration(
            color: Color(AppColors.surface2), shape: BoxShape.circle,
          ),
          child: contact.avatarUrl != null
              ? ClipOval(child: Image.network(contact.avatarUrl!, fit: BoxFit.cover))
              : Center(
                  child: Text(
                    contact.name.isNotEmpty ? contact.name[0].toUpperCase() : '?',
                    style: const TextStyle(color: Color(AppColors.accent),
                        fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
        ),
        const SizedBox(width: 14),

        // Info
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(contact.name, style: const TextStyle(
              color: Color(AppColors.text), fontSize: 15, fontWeight: FontWeight.w700)),
          if (contact.jobTitle != null || contact.company != null)
            Text(
              [contact.jobTitle, contact.company].whereType<String>().join(' · '),
              style: const TextStyle(color: Color(AppColors.textMuted), fontSize: 12),
            ),
          const SizedBox(height: 6),
          // Platform badges
          Wrap(
            spacing: 4,
            children: contact.platforms.map((p) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Color(p.brandColor).withOpacity(0.1),
                borderRadius: BorderRadius.circular(100),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _PlatformIcon(platform: p, size: 10),
                const SizedBox(width: 4),
                Text(p.label, style: TextStyle(
                    color: Color(p.brandColor), fontSize: 10, fontWeight: FontWeight.w600)),
              ]),
            )).toList(),
          ),
        ])),

        // Quick actions
        Column(children: [
          if (contact.phone != null)
            GestureDetector(
              onTap: () => socialAuthService.openWhatsAppChat(contact.phone!),
              child: const Icon(Icons.chat_rounded, color: Color(AppColors.whatsapp), size: 22),
            ),
        ]),
      ]),
    );
  }
}

class _ContactSkeleton extends StatelessWidget {
  const _ContactSkeleton();
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Row(children: [
      _Shimmer(width: 48, height: 48, radius: 24),
      const SizedBox(width: 14),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Shimmer(width: 140, height: 12),
        const SizedBox(height: 6),
        _Shimmer(width: 100, height: 10),
      ]),
    ]),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 5 – ADMIN
// ─────────────────────────────────────────────────────────────────────────────

class _AdminTab extends ConsumerWidget {
  const _AdminTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(usersListProvider);
    return CustomScrollView(slivers: [
      SliverAppBar(
        pinned: true,
        backgroundColor: const Color(AppColors.bg),
        title: Text('Admin — All Users', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
      ),
      usersAsync.when(
        loading: () => const SliverFillRemaining(child: Center(child: CircularProgressIndicator())),
        error: (e, _) => SliverFillRemaining(
            child: Center(child: Text('$e', style: const TextStyle(color: Color(AppColors.error))))),
        data: (users) => SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList(delegate: SliverChildBuilderDelegate(
            (ctx, i) => _UserListTile(user: users[i]),
            childCount: users.length,
          )),
        ),
      ),
    ]);
  }
}

class _UserListTile extends StatelessWidget {
  final UserProfile user;
  const _UserListTile({required this.user});
  @override
  Widget build(BuildContext context) {
    final initials = user.name.split(' ').take(2)
        .map((n) => n.isNotEmpty ? n[0].toUpperCase() : '').join();
    return GestureDetector(
      onTap: () => context.push('/users/${user.id}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(AppColors.surface),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(AppColors.border)),
        ),
        child: Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: const Color(AppColors.accent).withOpacity(0.2),
            child: Text(initials, style: const TextStyle(color: Color(AppColors.accent), fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(user.name, style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w700, color: Color(AppColors.text))),
            Text(user.phone.isNotEmpty ? user.phone : user.email,
                style: const TextStyle(fontSize: 13, color: Color(AppColors.textMuted))),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            _Pill(label: '${user.mediaCount} media', color: const Color(AppColors.accent)),
            const SizedBox(height: 4),
            _Pill(label: '${user.secretCount} secret', color: const Color(AppColors.error)),
          ]),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right_rounded, color: Color(AppColors.textMuted)),
        ]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label; final Color color;
  const _Pill({required this.label, required this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(100)),
    child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 6 – PROFILE
// ─────────────────────────────────────────────────────────────────────────────

class _ProfileTab extends ConsumerWidget {
  const _ProfileTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    return CustomScrollView(slivers: [
      SliverAppBar(
        pinned: true, expandedHeight: 200,
        backgroundColor: const Color(AppColors.bg),
        flexibleSpace: FlexibleSpaceBar(
          background: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [Color(AppColors.accent), Color(AppColors.accent2)],
              ),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const SizedBox(height: 40),
              CircleAvatar(
                radius: 40,
                backgroundColor: Colors.white.withOpacity(0.2),
                child: Text(
                  user?.name.split(' ').take(2).map((n) => n.isNotEmpty ? n[0] : '').join().toUpperCase() ?? 'U',
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 10),
              Text(user?.name ?? '', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
              Text(user?.email ?? '', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 13)),
            ]),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            // Connected platforms summary
            _SectionTitle('Connected Platforms'),
            Consumer(builder: (ctx, ref, _) {
              final conns = ref.watch(connectionsProvider).valueOrNull ?? [];
              final connected = conns.where((c) => c.connected).toList();
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: SocialPlatform.values.map((p) {
                  final isOn = connected.any((c) => c.platform == p);
                  return Column(children: [
                    Container(
                      width: 52, height: 52,
                      decoration: BoxDecoration(
                        color: isOn
                            ? Color(p.brandColor).withOpacity(0.15)
                            : const Color(AppColors.surface2),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isOn ? Color(p.brandColor) : const Color(AppColors.border),
                          width: isOn ? 2 : 1,
                        ),
                      ),
                      child: _PlatformIcon(
                          platform: p, size: 24,
                          color: isOn ? Color(p.brandColor) : const Color(AppColors.textMuted)),
                    ),
                    const SizedBox(height: 4),
                    Text(p.label.substring(0, 2),
                        style: TextStyle(
                          color: isOn ? Color(p.brandColor) : const Color(AppColors.textMuted),
                          fontSize: 10, fontWeight: FontWeight.w700,
                        )),
                  ]);
                }).toList(),
              );
            }),
            const SizedBox(height: 24),

            // Info rows
            _SectionTitle('Account Info'),
            _InfoRow(icon: Icons.phone_rounded,   label: 'Phone', value: user?.phone ?? '-'),
            _InfoRow(icon: Icons.email_rounded,   label: 'Email', value: user?.email ?? '-'),
            if (user?.country != null)
              _InfoRow(icon: Icons.location_on_rounded, label: 'Location',
                  value: '${user?.city ?? ''} ${user?.country ?? ''}'.trim()),
            const SizedBox(height: 32),

            OutlinedButton.icon(
              onPressed: () => ref.read(authProvider.notifier).logout(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 54),
                side: const BorderSide(color: Color(AppColors.error)),
                foregroundColor: const Color(AppColors.error),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.logout_rounded),
              label: Text('Sign Out', style: GoogleFonts.outfit(fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(title, style: const TextStyle(
          color: Color(AppColors.text), fontSize: 16, fontWeight: FontWeight.w800)),
    ),
  );
}

class _InfoRow extends StatelessWidget {
  final IconData icon; final String label, value;
  const _InfoRow({required this.icon, required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(AppColors.surface),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(AppColors.border)),
    ),
    child: Row(children: [
      Icon(icon, size: 18, color: const Color(AppColors.accent)),
      const SizedBox(width: 12),
      Text(label, style: const TextStyle(color: Color(AppColors.textMuted), fontSize: 13, fontWeight: FontWeight.w600)),
      const Spacer(),
      Text(value, style: const TextStyle(color: Color(AppColors.text), fontSize: 14, fontWeight: FontWeight.w600)),
    ]),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// SHARED WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

/// Renders the right icon for each platform using Flutter's built-in icons
class _PlatformIcon extends StatelessWidget {
  final SocialPlatform platform;
  final double size;
  final Color? color;
  const _PlatformIcon({required this.platform, required this.size, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Color(platform.brandColor);
    switch (platform) {
      case SocialPlatform.facebook:
        return Icon(Icons.facebook_rounded, color: c, size: size);
      case SocialPlatform.instagram:
        return Icon(Icons.camera_alt_rounded, color: c, size: size);
      case SocialPlatform.whatsapp:
        return Icon(Icons.chat_rounded, color: c, size: size);
      case SocialPlatform.linkedin:
        return Icon(Icons.work_rounded, color: c, size: size);
    }
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  const _ErrorCard({required this.message});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(AppColors.error).withOpacity(0.08),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(AppColors.error).withOpacity(0.3)),
    ),
    child: Row(children: [
      const Icon(Icons.error_outline_rounded, color: Color(AppColors.error)),
      const SizedBox(width: 12),
      Expanded(child: Text(message,
          style: const TextStyle(color: Color(AppColors.error), fontSize: 13))),
    ]),
  );
}