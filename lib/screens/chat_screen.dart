// ── lib/screens/chat_screen.dart ─────────────────────────────────────────────
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../constants.dart';
import '../models/models.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final String threadId;
  final SocialPlatform platform;
  const ChatScreen({super.key, required this.threadId, required this.platform});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _msgCtrl    = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _loading = true;
  bool _sending = false;
  InboxThread? _thread;

  @override
  void initState() {
    super.initState();
    _loadThread();
  }

  Future<void> _loadThread() async {
    try {
      final thread = await apiService.getThreadMessages(widget.threadId);
      setState(() {
        _thread   = thread;
        _messages.addAll(thread.messages);
        _loading  = false;
      });
      _scrollToBottom();
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final body = _msgCtrl.text.trim();
    if (body.isEmpty || _sending) return;

    _msgCtrl.clear();
    setState(() => _sending = true);

    // Optimistic insert
    final optimistic = ChatMessage(
      id:       'pending_${DateTime.now().millisecondsSinceEpoch}',
      threadId: widget.threadId,
      body:     body,
      fromMe:   true,
      sentAt:   DateTime.now(),
    );
    setState(() => _messages.add(optimistic));
    _scrollToBottom();

    try {
      final sent = await apiService.sendMessage(
        threadId: widget.threadId,
        body:     body,
        platform: widget.platform,
      );
      // Replace optimistic with confirmed
      setState(() {
        final idx = _messages.indexWhere((m) => m.id == optimistic.id);
        if (idx != -1) _messages[idx] = sent;
      });
    } catch (_) {
      // Remove optimistic on failure
      setState(() => _messages.removeWhere((m) => m.id == optimistic.id));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to send message')),
      );
    } finally {
      setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = Color(widget.platform.brandColor);

    return Scaffold(
      backgroundColor: const Color(AppColors.bg),
      appBar: AppBar(
        backgroundColor: const Color(AppColors.surface),
        leading: const BackButton(),
        title: _thread == null
            ? Text(widget.platform.label,
                style: GoogleFonts.outfit(fontWeight: FontWeight.w800))
            : Row(children: [
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: _thread!.participantAvatar != null
                      ? ClipOval(child: Image.network(_thread!.participantAvatar!, fit: BoxFit.cover))
                      : Center(child: Text(
                          _thread!.participantName.isNotEmpty
                              ? _thread!.participantName[0].toUpperCase() : '?',
                          style: TextStyle(color: color, fontWeight: FontWeight.w800),
                        )),
                ),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_thread!.participantName,
                      style: GoogleFonts.outfit(fontSize: 15, fontWeight: FontWeight.w800,
                          color: const Color(AppColors.text))),
                  Row(children: [
                    Icon(Icons.circle, color: color, size: 8),
                    const SizedBox(width: 4),
                    Text(widget.platform.label,
                        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
                  ]),
                ]),
              ]),
      ),

      body: Column(children: [
        // Messages
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
                  ? Center(
                      child: Text('No messages yet',
                          style: TextStyle(color: const Color(AppColors.textMuted))),
                    )
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) => _MessageBubble(
                        message: _messages[i],
                        platformColor: color,
                      ),
                    ),
        ),

        // Input bar
        Container(
          padding: EdgeInsets.fromLTRB(
            16, 12, 16, MediaQuery.of(context).viewInsets.bottom + 12,
          ),
          decoration: BoxDecoration(
            color: const Color(AppColors.surface),
            border: Border(top: BorderSide(color: const Color(AppColors.border))),
          ),
          child: Row(children: [
            // Attachment
            GestureDetector(
              onTap: () {}, // TODO: image picker
              child: const Icon(Icons.attach_file_rounded,
                  color: Color(AppColors.textMuted), size: 22),
            ),
            const SizedBox(width: 12),
            // Text input
            Expanded(
              child: TextField(
                controller: _msgCtrl,
                maxLines: 4, minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Message…',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: const Color(AppColors.surface2),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 10),
            // Send button
            GestureDetector(
              onTap: _send,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
                child: _sending
                    ? const Padding(
                        padding: EdgeInsets.all(10),
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final Color platformColor;
  const _MessageBubble({required this.message, required this.platformColor});

  @override
  Widget build(BuildContext context) {
    final fromMe = message.fromMe;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: fromMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!fromMe) ...[
            Container(
              width: 28, height: 28,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: platformColor.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.person_rounded, color: platformColor, size: 16),
            ),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  fromMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: fromMe
                        ? platformColor
                        : const Color(AppColors.surface2),
                    borderRadius: BorderRadius.only(
                      topLeft:     const Radius.circular(18),
                      topRight:    const Radius.circular(18),
                      bottomLeft:  Radius.circular(fromMe ? 18 : 4),
                      bottomRight: Radius.circular(fromMe ? 4 : 18),
                    ),
                  ),
                  child: Text(
                    message.body,
                    style: TextStyle(
                      color: fromMe ? Colors.white : const Color(AppColors.text),
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timeago.format(message.sentAt),
                  style: const TextStyle(
                      color: Color(AppColors.textMuted), fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}