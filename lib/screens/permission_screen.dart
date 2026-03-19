// ── lib/screens/permission_screen.dart ───────────────────────────────────────
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import '../models/models.dart';
import '../services/media_vault_service.dart';

class PermissionScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const PermissionScreen({super.key, required this.onComplete});
  @override
  State<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends State<PermissionScreen> {
  DevicePermissions _status = const DevicePermissions();
  bool _requesting = false;

  @override
  void initState() {
    super.initState();
    _checkCurrent();
  }

  Future<void> _checkCurrent() async {
    final s = await mediaVaultService.checkPermissions();
    setState(() => _status = s);
  }

  Future<void> _requestAll() async {
    setState(() => _requesting = true);
    final s = await mediaVaultService.requestPermissions();
    setState(() { _status = s; _requesting = false; });
    if (s.allGranted) widget.onComplete();
  }

  Future<void> _openSettings() => ph.openAppSettings();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            const SizedBox(height: 40),
            Container(
              width: 100, height: 100,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF7C5CFC), Color(0xFFFC5C7D)],
                ),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(Icons.shield_rounded, color: Colors.white, size: 52),
            ),
            const SizedBox(height: 28),
            Text('Permissions\nRequired',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 34, fontWeight: FontWeight.w800,
                color: const Color(0xFFF0F0FF), height: 1.1,
              )),
            const SizedBox(height: 12),
            const Text(
              'To capture and store media, SocialConnect\nneeds these permissions on your device.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF6B6B8A), fontSize: 15, height: 1.6),
            ),
            const SizedBox(height: 36),
            _PermCard(icon: Icons.camera_alt_rounded,    title: 'Camera',       desc: 'Capture photos and videos.',        granted: _status.camera),
            _PermCard(icon: Icons.photo_library_rounded, title: 'Photo Library', desc: 'Import from your gallery.',         granted: _status.photos),
            _PermCard(icon: Icons.mic_rounded,           title: 'Microphone',   desc: 'Record audio with videos.',         granted: _status.microphone),
            _PermCard(icon: Icons.folder_rounded,        title: 'Storage',      desc: 'Save encrypted files to vault.',    granted: _status.storage),
            const SizedBox(height: 32),
            if (_status.allGranted) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF25D366).withOpacity(0.3)),
                ),
                child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF25D366), size: 22),
                  SizedBox(width: 10),
                  Text('All permissions granted!',
                      style: TextStyle(color: Color(0xFF25D366), fontWeight: FontWeight.w700, fontSize: 15)),
                ]),
              ),
              const SizedBox(height: 20),
              ElevatedButton(onPressed: widget.onComplete, child: const Text('Continue')),
            ] else ...[
              ElevatedButton(
                onPressed: _requesting ? null : _requestAll,
                child: _requesting
                    ? const SizedBox(height: 22, width: 22,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : const Text('Grant Permissions'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _openSettings,
                child: const Text('Open App Settings',
                    style: TextStyle(color: Color(0xFF6B6B8A), decoration: TextDecoration.underline)),
              ),
              TextButton(
                onPressed: widget.onComplete,
                child: const Text('Skip for now', style: TextStyle(color: Color(0xFF6B6B8A))),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _PermCard extends StatelessWidget {
  final IconData icon; final String title, desc; final bool granted;
  const _PermCard({required this.icon, required this.title, required this.desc, required this.granted});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: const Color(0xFF13131A),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: granted ? const Color(0xFF25D366).withOpacity(0.3) : const Color(0x12FFFFFF),
      ),
    ),
    child: Row(children: [
      Container(
        width: 46, height: 46,
        decoration: BoxDecoration(
          color: granted
              ? const Color(0xFF25D366).withOpacity(0.12)
              : const Color(0xFF7C5CFC).withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: granted ? const Color(0xFF25D366) : const Color(0xFF7C5CFC), size: 22),
      ),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(color: Color(0xFFF0F0FF), fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 3),
        Text(desc,  style: const TextStyle(color: Color(0xFF6B6B8A), fontSize: 12, height: 1.4)),
      ])),
      const SizedBox(width: 10),
      Icon(
        granted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
        color: granted ? const Color(0xFF25D366) : const Color(0xFF6B6B8A),
        size: 22,
      ),
    ]),
  );
}