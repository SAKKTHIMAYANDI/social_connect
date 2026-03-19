// ── lib/screens/auth_screens.dart ────────────────────────────────────────────
// NO intl_phone_field dependency — uses plain TextField for phone.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import '../providers/auth_provider.dart';

// ── Welcome ───────────────────────────────────────────────────────────────────

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double>   _fadeIn;

  @override
  void initState() {
    super.initState();
    _ctrl   = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    _fadeIn = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.forward();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        Positioned(top: -80, left: -60,     child: _Orb(color: const Color(0xFF7C5CFC), size: 280)),
        Positioned(bottom: 100, right: -40, child: _Orb(color: const Color(0xFFFC5C7D), size: 200)),
        SafeArea(
          child: FadeTransition(
            opacity: _fadeIn,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 60),
                Container(
                  width: 64, height: 64,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF7C5CFC), Color(0xFFFC5C7D)]),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(Icons.hub_rounded, color: Colors.white, size: 34),
                ),
                const SizedBox(height: 40),
                Text('Social\nConnect', style: GoogleFonts.outfit(
                  fontSize: 52, fontWeight: FontWeight.w900, color: const Color(0xFFF0F0FF), height: 1.05,
                )),
                const SizedBox(height: 16),
                const Text(
                  'One app.\nFacebook, Instagram, WhatsApp, LinkedIn.',
                  style: TextStyle(fontSize: 17, color: Color(0xFF6B6B8A), fontWeight: FontWeight.w500, height: 1.6),
                ),
                const Spacer(),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _FeaturePill(icon: Icons.dynamic_feed_rounded, label: 'Unified Feed'),
                  _FeaturePill(icon: Icons.chat_bubble_rounded,  label: 'Unified Inbox'),
                  _FeaturePill(icon: Icons.people_alt_rounded,   label: 'All Contacts'),
                  _FeaturePill(icon: Icons.lock_rounded,         label: 'Media Vault'),
                ]),
                const SizedBox(height: 40),
                ElevatedButton(
                  onPressed: () => context.push('/register'),
                  child: const Text('Get Started'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => context.push('/login'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 58),
                    side: const BorderSide(color: Color(0xFF7C5CFC)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    foregroundColor: const Color(0xFF7C5CFC),
                  ),
                  child: Text('Sign In', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 32),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Orb extends StatelessWidget {
  final Color color; final double size;
  const _Orb({required this.color, required this.size});
  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(colors: [color.withOpacity(0.3), Colors.transparent]),
    ),
  );
}

class _FeaturePill extends StatelessWidget {
  final IconData icon; final String label;
  const _FeaturePill({required this.icon, required this.label});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xFF1C1C27),
      borderRadius: BorderRadius.circular(100),
      border: Border.all(color: const Color(0x12FFFFFF)),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: const Color(0xFF7C5CFC)),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 13, color: Color(0xFFF0F0FF), fontWeight: FontWeight.w600)),
    ]),
  );
}

// ── Login ─────────────────────────────────────────────────────────────────────

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _loginCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool  _loading   = false;
  bool  _obscure   = true;
  String? _error;

  @override
  void dispose() { _loginCtrl.dispose(); _passCtrl.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_loading) return;
    setState(() { _loading = true; _error = null; });
    try {
      await ref.read(authProvider.notifier).login(_loginCtrl.text.trim(), _passCtrl.text);
    } catch (e) {
      setState(() { _error = e.toString().replaceFirst('Exception: ', ''); });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFFF0F0FF)),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Welcome\nback 👋', style: GoogleFonts.outfit(
              fontSize: 40, fontWeight: FontWeight.w800, color: const Color(0xFFF0F0FF), height: 1.1,
            )),
            const SizedBox(height: 8),
            const Text('Sign in to your account',
                style: TextStyle(color: Color(0xFF6B6B8A), fontSize: 16)),
            const SizedBox(height: 40),
            if (_error != null) _ErrorBanner(message: _error!),
            TextField(
              controller: _loginCtrl,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: Color(0xFFF0F0FF)),
              decoration: const InputDecoration(
                hintText: 'Email or phone',
                prefixIcon: Icon(Icons.person_outline_rounded, color: Color(0xFF6B6B8A)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              onSubmitted: (_) => _submit(),
              style: const TextStyle(color: Color(0xFFF0F0FF)),
              decoration: InputDecoration(
                hintText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline_rounded, color: Color(0xFF6B6B8A)),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: const Color(0xFF6B6B8A)),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(height: 22, width: 22,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('Sign In'),
            ),
            const SizedBox(height: 24),
            Center(
              child: TextButton(
                onPressed: () => context.push('/register'),
                child: const Text.rich(TextSpan(
                  text: "Don't have an account? ",
                  style: TextStyle(color: Color(0xFF6B6B8A)),
                  children: [TextSpan(text: 'Register',
                      style: TextStyle(color: Color(0xFF7C5CFC), fontWeight: FontWeight.w700))],
                )),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Register ──────────────────────────────────────────────────────────────────

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _firstCtrl = TextEditingController();
  final _lastCtrl  = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  String _fullPhoneNumber = '';
  bool  _loading   = false;
  bool  _obscure   = true;
  String? _error;

  @override
  void dispose() {
    _firstCtrl.dispose(); _lastCtrl.dispose(); _phoneCtrl.dispose();
    _emailCtrl.dispose(); _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_firstCtrl.text.trim().isEmpty || _lastCtrl.text.trim().isEmpty) {
      setState(() => _error = 'First and last name are required'); return;
    }
    if (_fullPhoneNumber.isEmpty && _phoneCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Phone number is required'); return;
    }
    if (_passCtrl.text.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters'); return;
    }
    if (_loading) return;
    setState(() { _loading = true; _error = null; });
    try {
      await ref.read(authProvider.notifier).register(
        firstName: _firstCtrl.text.trim(),
        lastName:  _lastCtrl.text.trim(),
        phone:     _fullPhoneNumber.isEmpty ? _phoneCtrl.text.trim() : _fullPhoneNumber,
        email:     _emailCtrl.text.trim(),
        password:  _passCtrl.text,
      );
    } catch (e) {
      setState(() { _error = e.toString().replaceFirst('Exception: ', ''); });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFFF0F0FF)),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Create\nAccount ✨', style: GoogleFonts.outfit(
              fontSize: 40, fontWeight: FontWeight.w800, color: const Color(0xFFF0F0FF), height: 1.1,
            )),
            const SizedBox(height: 8),
            const Text('Join SocialConnect today',
                style: TextStyle(color: Color(0xFF6B6B8A), fontSize: 16)),
            const SizedBox(height: 36),
            if (_error != null) _ErrorBanner(message: _error!),

            Row(children: [
              Expanded(child: TextField(
                controller: _firstCtrl,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(color: Color(0xFFF0F0FF)),
                decoration: const InputDecoration(hintText: 'First name'),
              )),
              const SizedBox(width: 12),
              Expanded(child: TextField(
                controller: _lastCtrl,
                textCapitalization: TextCapitalization.words,
                style: const TextStyle(color: Color(0xFFF0F0FF)),
                decoration: const InputDecoration(hintText: 'Last name'),
              )),
            ]),
            const SizedBox(height: 16),

            IntlPhoneField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              style: const TextStyle(color: Color(0xFFF0F0FF)),
              dropdownTextStyle: const TextStyle(color: Color(0xFFF0F0FF)),
              dropdownIcon: const Icon(Icons.arrow_drop_down, color: Color(0xFF6B6B8A)),
              flagsButtonPadding: const EdgeInsets.only(left: 12),
              decoration: const InputDecoration(
                hintText: 'Phone number',
                counterText: '',
              ),
              initialCountryCode: 'MU',
              onChanged: (phone) {
                _fullPhoneNumber = phone.completeNumber;
              },
            ),

            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: Color(0xFFF0F0FF)),
              decoration: const InputDecoration(
                hintText: 'Email address (optional)',
                prefixIcon: Icon(Icons.email_outlined, color: Color(0xFF6B6B8A)),
              ),
            ),
            const SizedBox(height: 16),

            TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              style: const TextStyle(color: Color(0xFFF0F0FF)),
              decoration: InputDecoration(
                hintText: 'Password (min. 8 characters)',
                prefixIcon: const Icon(Icons.lock_outline_rounded, color: Color(0xFF6B6B8A)),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: const Color(0xFF6B6B8A)),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 32),

            ElevatedButton(
              onPressed: _loading ? null : _submit,
              child: _loading
                  ? const SizedBox(height: 22, width: 22,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                  : const Text('Create Account'),
            ),
            const SizedBox(height: 24),
            Center(
              child: TextButton(
                onPressed: () => context.pop(),
                child: const Text.rich(TextSpan(
                  text: 'Already have an account? ',
                  style: TextStyle(color: Color(0xFF6B6B8A)),
                  children: [TextSpan(text: 'Sign In',
                      style: TextStyle(color: Color(0xFF7C5CFC), fontWeight: FontWeight.w700))],
                )),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 20),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xFF2A1020),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFFC5C7D).withOpacity(0.4)),
    ),
    child: Row(children: [
      const Icon(Icons.error_outline_rounded, color: Color(0xFFFC5C7D), size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(message,
          style: const TextStyle(color: Color(0xFFFC5C7D), fontSize: 14))),
    ]),
  );
}