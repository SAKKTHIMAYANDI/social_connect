// ── lib/constants.dart ────────────────────────────────────────────────────────
// STEP-BY-STEP SETUP GUIDE (read before running):
//
// 1. FACEBOOK + INSTAGRAM
//    → Go to https://developers.facebook.com → Create App → Business type
//    → Add products: "Facebook Login", "Instagram Basic Display", "Messenger"
//    → Under Facebook Login → Settings: add OAuth redirect URI
//       Android: "fbAPP_ID://authorize"
//       iOS:     add "fbAPP_ID" to CFBundleURLSchemes in Info.plist
//    → Copy App ID and App Secret below
//
// 2. WHATSAPP BUSINESS API
//    → Same Meta app: add "WhatsApp" product
//    → WhatsApp → Getting Started → get test Phone Number ID + Access Token
//    → For production: apply for permanent phone number
//    → Set WEBHOOK_VERIFY_TOKEN (any random string) in WhatsApp dashboard
//       pointing to: https://YOUR_ODOO_SERVER/api/social_connect/whatsapp/webhook
//
// 3. LINKEDIN
//    → Go to https://www.linkedin.com/developers → Create App
//    → Products: "Sign In with LinkedIn using OpenID Connect" + "Share on LinkedIn"
//    → OAuth 2.0 settings → Add redirect URL:
//       https://YOUR_ODOO_SERVER/api/social_connect/linkedin/callback
//    → Copy Client ID and Client Secret below
//
// 4. ODOO SERVER
//    → Set odooBaseUrl to your server IP / domain
//    → For Android emulator: 10.0.2.2
//    → For iOS simulator: localhost
//    → For physical device: your machine IP e.g. 192.168.1.100
// ─────────────────────────────────────────────────────────────────────────────

class AppColors {
  // Backgrounds
  static const bg          = 0xFF080810;
  static const surface     = 0xFF13131A;
  static const surface2    = 0xFF1C1C27;

  // Accent
  static const accent      = 0xFF7C5CFC;
  static const accentLight = 0xFF9B6EFF;
  static const accent2     = 0xFFFC5C7D;

  // Text
  static const text        = 0xFFF0F0FF;
  static const textMuted   = 0xFF6B6B8A;
  static const border      = 0x12FFFFFF;

  // Status
  static const success     = 0xFF25D366;
  static const error       = 0xFFFC5C7D;

  // Platform brand colours
  static const facebook    = 0xFF1877F2;
  static const instagram   = 0xFFE1306C;
  static const whatsapp    = 0xFF25D366;
  static const linkedin    = 0xFF0A66C2;
}

class AppConfig {
  // ── Odoo server ───────────────────────────────────────────────────────────
  // Android emulator → 10.0.2.2 | physical device → your LAN IP
  static const odooBaseUrl   = 'http://192.168.100.147:8069';
  static const odooDB        = 'odoo_test';

  // ── Facebook / Instagram (Meta Developer App) ─────────────────────────────
  // https://developers.facebook.com → Your App → Settings → Basic
  static const facebookAppId     = 'YOUR_FACEBOOK_APP_ID';
  static const facebookAppSecret = 'YOUR_FACEBOOK_APP_SECRET';

  // Permissions your app requests at Facebook Login
  // "pages_messaging" required for Messenger send/receive
  // "instagram_basic"  + "instagram_manage_messages" for Instagram DMs
  static const facebookPermissions = [
    'email',
    'public_profile',
    'pages_show_list',
    'pages_messaging',
    'instagram_basic',
    'instagram_manage_messages',
    'instagram_content_publish',
  ];

  // ── WhatsApp Business Cloud API ───────────────────────────────────────────
  // Meta App → WhatsApp → Getting Started
  static const whatsappPhoneNumberId   = 'YOUR_PHONE_NUMBER_ID';
  static const whatsappBusinessAcctId  = 'YOUR_WABA_ID';
  // Permanent token (System User token from Meta Business Manager)
  static const whatsappAccessToken     = 'YOUR_WHATSAPP_PERMANENT_TOKEN';
  // Random string you set in the Meta dashboard webhook config
  static const whatsappWebhookToken    = 'YOUR_WEBHOOK_VERIFY_TOKEN';

  // ── LinkedIn ──────────────────────────────────────────────────────────────
  // https://www.linkedin.com/developers → Your App → Auth
  static const linkedinClientId     = 'YOUR_LINKEDIN_CLIENT_ID';
  static const linkedinClientSecret = 'YOUR_LINKEDIN_CLIENT_SECRET';
  // Must match exactly what you added in LinkedIn App OAuth settings.
  // Use your app's custom scheme so flutter_web_auth_2 can capture the redirect.
  // Format: <scheme>://<any-path>
  // Add this to LinkedIn Developer App → Auth → Authorized redirect URLs.
  static const linkedinRedirectUri  =
      'socialconnect://linkedin/callback';
  static const linkedinScopes = [
    'openid', 'profile', 'email',
    'w_member_social',   // post on behalf of user
    'r_emailaddress',
    'r_liteprofile',
  ];

  // ── Odoo OAuth2 PKCE (existing) ───────────────────────────────────────────
  static const oauthClientId    = 'sc_mobile_app';
  static const oauthRedirectUri = 'socialconnect://oauth2/callback';

  // ── REST endpoints ────────────────────────────────────────────────────────
  static String get registerUrl        => '$odooBaseUrl/api/social_connect/register';
  static String get loginUrl           => '$odooBaseUrl/api/social_connect/login';
  static String get profileUrl         => '$odooBaseUrl/api/social_connect/profile';

  // Platform token storage/exchange
  static String get connectPlatformUrl => '$odooBaseUrl/api/social_connect/platform/connect';
  static String get disconnectPlatform => '$odooBaseUrl/api/social_connect/platform/disconnect';

  // Unified feed
  static String get feedUrl            => '$odooBaseUrl/api/social_connect/feed';

  // Unified inbox
  static String get inboxUrl           => '$odooBaseUrl/api/social_connect/inbox';
  static String get sendMessageUrl     => '$odooBaseUrl/api/social_connect/inbox/send';

  // Contacts
  static String get contactsUrl        => '$odooBaseUrl/api/social_connect/contacts';

  // Admin
  static String get usersUrl           => '$odooBaseUrl/api/social_connect/users';
  static String get userDetailUrl      => '$odooBaseUrl/api/social_connect/user';

  // Media
  static String get uploadMediaUrl     => '$odooBaseUrl/api/social_connect/media/upload';
  static String get listMediaUrl       => '$odooBaseUrl/api/social_connect/media/list';

  // WhatsApp webhook (Odoo receives Meta push notifications here)
  static String get whatsappWebhookUrl =>
      '$odooBaseUrl/api/social_connect/whatsapp/webhook';

  // ── Secure storage keys ───────────────────────────────────────────────────
  static const keyAccessToken       = 'sc_access_token';
  static const keyRefreshToken      = 'sc_refresh_token';
  static const keyUser              = 'sc_user';
  static const keySessionId         = 'sc_session_id';
  static const keySecretPin         = 'sc_secret_pin';

  // Per-platform tokens (stored after OAuth)
  static const keyFacebookToken     = 'sc_fb_token';
  static const keyFacebookPageId    = 'sc_fb_page_id';
  static const keyInstagramToken    = 'sc_ig_token';
  static const keyInstagramUserId   = 'sc_ig_user_id';
  static const keyLinkedInToken     = 'sc_li_token';
  static const keyLinkedInPersonUrn = 'sc_li_urn';
  // WhatsApp: no per-user token — all messages go via the Business API
  // using whatsappAccessToken above. The user's WA number is their phone.

  // ── Secret folder (existing) ──────────────────────────────────────────────
  static const secretFolderName = '.sc_vault';
}