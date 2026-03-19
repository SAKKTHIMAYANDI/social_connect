// ── lib/services/social_auth_service.dart ────────────────────────────────────
//
// OAuth login for Facebook, Instagram, LinkedIn.
// WhatsApp uses the Business API — no per-user OAuth needed.
//
// Package versions:
//   flutter_facebook_auth  ^7.1.1
//   flutter_web_auth_2     ^4.0.0   ← replaces linkedin_login (unstable API)
//   url_launcher           ^6.3.0
//   dio                    ^5.4.3   ← already in project, used for LinkedIn API calls
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:dio/dio.dart';
import '../constants.dart';
import '../models/models.dart';
import 'api_service.dart';

class SocialAuthService {
  final _storage = const FlutterSecureStorage();
  final _dio     = Dio();

  // ─── FACEBOOK ─────────────────────────────────────────────────────────────

  Future<PlatformConnection?> connectFacebook() async {
    try {
      final result = await FacebookAuth.instance.login(
        permissions: AppConfig.facebookPermissions,
      );
      if (result.status != LoginStatus.success) return null;

      final token    = result.accessToken!.tokenString;
      final userData = await FacebookAuth.instance.getUserData(
        fields: 'name,email,picture.type(large)',
      );

      await _storage.write(key: AppConfig.keyFacebookToken, value: token);

      return apiService.connectPlatform(
        platform:    'facebook',
        accessToken: token,
        handle:      userData['email'] as String? ?? '',
        displayName: userData['name']  as String? ?? '',
        avatarUrl:   userData['picture']?['data']?['url'] as String?,
      );
    } catch (e) {
      debugPrint('Facebook login error: $e');
      return null;
    }
  }

  // ─── INSTAGRAM ────────────────────────────────────────────────────────────

  Future<PlatformConnection?> connectInstagram() async {
    try {
      final result = await FacebookAuth.instance.login(
        permissions: [
          'instagram_basic',
          'instagram_content_publish',
          'instagram_manage_messages',
          'pages_show_list',
        ],
      );
      if (result.status != LoginStatus.success) return null;

      final token = result.accessToken!.tokenString;
      await _storage.write(key: AppConfig.keyInstagramToken, value: token);

      return apiService.connectPlatform(
        platform:    'instagram',
        accessToken: token,
        handle:      '',
        displayName: '',
      );
    } catch (e) {
      debugPrint('Instagram login error: $e');
      return null;
    }
  }

  // ─── LINKEDIN (manual OAuth2 PKCE — no third-party package) ──────────────
  //
  // Flow:
  //   1. Generate PKCE code_verifier + code_challenge
  //   2. Open LinkedIn authorize URL in an in-app browser (flutter_web_auth_2)
  //   3. LinkedIn redirects to our callback URI with ?code=...
  //   4. Exchange code → access_token via POST to LinkedIn token endpoint
  //   5. Fetch /v2/userinfo (OpenID Connect) to get name, email, sub
  //   6. Store token + call Odoo to persist
  //
  // Setup required in LinkedIn Developer App:
  //   - Authorized redirect URLs: add AppConfig.linkedinRedirectUri
  //   - Products: "Sign In with LinkedIn using OpenID Connect"
  //   - android/app/src/main/AndroidManifest.xml: add intent-filter for
  //     the callback scheme (see AppConfig.linkedinRedirectUri)

  Future<PlatformConnection?> connectLinkedIn(BuildContext context) async {
    try {
      // ── Step 1: PKCE ─────────────────────────────────────────────────────
      final verifier   = _generateCodeVerifier();
      final challenge  = _generateCodeChallenge(verifier);
      final state      = _generateState();

      // ── Step 2: Build authorize URL ───────────────────────────────────────
      final scopes = AppConfig.linkedinScopes.join(' ');
      final authUrl = Uri.https('www.linkedin.com', '/oauth/v2/authorization', {
        'response_type':         'code',
        'client_id':             AppConfig.linkedinClientId,
        'redirect_uri':          AppConfig.linkedinRedirectUri,
        'state':                 state,
        'scope':                 scopes,
        'code_challenge':        challenge,
        'code_challenge_method': 'S256',
      });

      // ── Step 3: Open browser and wait for callback ─────────────────────────
      // flutter_web_auth_2 opens a Chrome Custom Tab / SFSafariViewController
      // and captures the redirect URI automatically.
      final callbackUri = await FlutterWebAuth2.authenticate(
        url:         authUrl.toString(),
        callbackUrlScheme: _linkedinCallbackScheme(),
      );

      final code = Uri.parse(callbackUri).queryParameters['code'];
      if (code == null || code.isEmpty) return null;

      // ── Step 4: Exchange code for access token ─────────────────────────────
      final tokenResp = await _dio.post(
        'https://www.linkedin.com/oauth/v2/accessToken',
        data: {
          'grant_type':    'authorization_code',
          'code':          code,
          'redirect_uri':  AppConfig.linkedinRedirectUri,
          'client_id':     AppConfig.linkedinClientId,
          'client_secret': AppConfig.linkedinClientSecret,
          'code_verifier': verifier,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
        ),
      );

      final accessToken = tokenResp.data['access_token'] as String? ?? '';
      if (accessToken.isEmpty) return null;

      // ── Step 5: Fetch user profile via OpenID Connect userinfo endpoint ────
      final profileResp = await _dio.get(
        'https://api.linkedin.com/v2/userinfo',
        options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );

      final profile    = profileResp.data as Map<String, dynamic>;
      final sub        = profile['sub']         as String? ?? '';
      final fullName   = profile['name']        as String? ?? '';
      final givenName  = profile['given_name']  as String? ?? '';
      final familyName = profile['family_name'] as String? ?? '';
      final email      = profile['email']       as String? ?? '';
      final picture    = profile['picture']     as String?;

      final displayName = fullName.isNotEmpty
          ? fullName
          : '$givenName $familyName'.trim();

      // ── Step 6: Persist ────────────────────────────────────────────────────
      await _storage.write(key: AppConfig.keyLinkedInToken,     value: accessToken);
      await _storage.write(key: AppConfig.keyLinkedInPersonUrn, value: sub);

      return apiService.connectPlatform(
        platform:    'linkedin',
        accessToken: accessToken,
        handle:      email.isNotEmpty ? email : sub,
        displayName: displayName,
        avatarUrl:   picture,
      );
    } catch (e) {
      debugPrint('LinkedIn login error: $e');
      return null;
    }
  }

  // ─── WHATSAPP ─────────────────────────────────────────────────────────────

  Future<PlatformConnection?> connectWhatsApp(String phoneNumber) async {
    try {
      return await apiService.connectPlatform(
        platform:    'whatsapp',
        accessToken: AppConfig.whatsappAccessToken,
        handle:      phoneNumber,
        displayName: phoneNumber,
      );
    } catch (e) {
      debugPrint('WhatsApp connect error: $e');
      return null;
    }
  }

  // ─── DISCONNECT ───────────────────────────────────────────────────────────

  Future<void> disconnect(SocialPlatform platform) async {
    await apiService.disconnectPlatform(platform.name);
    switch (platform) {
      case SocialPlatform.facebook:
        await FacebookAuth.instance.logOut();
        await _storage.delete(key: AppConfig.keyFacebookToken);
        break;
      case SocialPlatform.instagram:
        await _storage.delete(key: AppConfig.keyInstagramToken);
        break;
      case SocialPlatform.linkedin:
        await _storage.delete(key: AppConfig.keyLinkedInToken);
        await _storage.delete(key: AppConfig.keyLinkedInPersonUrn);
        break;
      case SocialPlatform.whatsapp:
        break;
    }
  }

  // ─── HELPERS ─────────────────────────────────────────────────────────────

  Future<String?> getToken(SocialPlatform platform) async {
    switch (platform) {
      case SocialPlatform.facebook:
        return _storage.read(key: AppConfig.keyFacebookToken);
      case SocialPlatform.instagram:
        return _storage.read(key: AppConfig.keyInstagramToken);
      case SocialPlatform.linkedin:
        return _storage.read(key: AppConfig.keyLinkedInToken);
      case SocialPlatform.whatsapp:
        return AppConfig.whatsappAccessToken;
    }
  }

  Future<void> openWhatsAppChat(String phoneE164, {String message = ''}) async {
    final uri = Uri.parse(
        'https://wa.me/$phoneE164?text=${Uri.encodeComponent(message)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> openProfileUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  // ─── PKCE helpers ─────────────────────────────────────────────────────────

  String _generateCodeVerifier() {
    final rng   = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  String _generateCodeChallenge(String verifier) {
    final bytes  = utf8.encode(verifier);
    final digest = sha256.convert(bytes);
    return base64UrlEncode(digest.bytes).replaceAll('=', '');
  }

  String _generateState() {
    final rng   = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Extract the URL scheme from the redirect URI.
  /// e.g. "socialconnect://oauth2/callback" → "socialconnect"
  String _linkedinCallbackScheme() {
    return Uri.parse(AppConfig.linkedinRedirectUri).scheme;
  }
}

final socialAuthService = SocialAuthService();