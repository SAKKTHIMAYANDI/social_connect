# SocialConnect Flutter — Complete Rewrite
### Flutter + Odoo 18 Enterprise | Media Vault | Secret Folder | User Tracking

---

## 📁 Project Structure

```
SocialConnectFlutter/
│
├── lib/
│   ├── main.dart                          # App entry, theme
│   ├── constants.dart                     # Colors, API config, storage keys
│   │
│   ├── models/
│   │   └── models.dart                    # UserProfile, SocialProfile, MediaItem, AuthState
│   │
│   ├── services/
│   │   ├── api_service.dart               # Dio HTTP client → Odoo REST API
│   │   └── media_vault_service.dart       # Camera, gallery, AES-256 encryption
│   │
│   ├── providers/
│   │   └── auth_provider.dart             # Riverpod: AuthNotifier, router, providers
│   │
│   └── screens/
│       ├── auth_screens.dart              # Welcome, Login, Register
│       ├── home_screen.dart               # All tabs (Social/Media/Vault/Users/Profile)
│       └── user_detail_screen.dart        # Admin: full user detail view
│
├── android/app/src/main/AndroidManifest.xml   # All Android permissions
├── ios/Runner/Info.plist                       # iOS permissions + URL scheme
│
└── odoo_module/social_connect_v2/
    ├── __manifest__.py
    ├── models/models.py                        # sc.user.profile, sc.media.item
    ├── controllers/main.py                     # All REST API endpoints
    ├── security/ir.model.access.csv
    └── views/sc_user_profile_views.xml         # Odoo admin UI
```

---

## 🚀 Quick Start

### 1 — Install Flutter
```bash
# https://docs.flutter.dev/get-started/install
flutter doctor
```

### 2 — Install Dependencies
```bash
cd SocialConnectFlutter
flutter pub get
```

### 3 — Configure Odoo Connection in `lib/constants.dart`
```dart
static const odooBaseUrl  = 'http://10.0.2.2:8069';   // Android emulator
// static const odooBaseUrl = 'http://localhost:8069'; // iOS simulator
// static const odooBaseUrl = 'https://yourserver.com'; // Production
static const odooDB        = 'your_database_name';
static const oauthClientId = 'sc_mobile_app';          // from Odoo Settings
```

### 4 — Install Odoo Module
```bash
cp -r odoo_module/social_connect_v2 /path/to/odoo/addons/
sudo systemctl restart odoo
odoo -d YOUR_DB --install social_connect_v2
```

### 5 — Configure OAuth2 in Odoo
Settings → Technical → OAuth → Providers → "Social Connect Mobile App":
- Client ID: `sc_mobile_app`
- Redirect URI: `socialconnect://oauth2/callback`
- Enable it

### 6 — Run the App
```bash
flutter run -d android   # Android
flutter run -d ios       # iOS
```

---

## 📸 Camera & Permissions

The app asks for these on first media action:

| Permission  | Android                   | iOS                              |
|-------------|---------------------------|----------------------------------|
| Camera      | CAMERA                    | NSCameraUsageDescription         |
| Microphone  | RECORD_AUDIO              | NSMicrophoneUsageDescription     |
| Photos      | READ_MEDIA_IMAGES/VIDEO   | NSPhotoLibraryUsageDescription   |
| Storage     | WRITE_EXTERNAL_STORAGE    | (automatic)                      |

All granted permissions are saved to the `sc.user.profile` model in Odoo with a timestamp.

---

## 🔒 Secret Vault — Encryption

```
Capture/Import → PIN set? → Encrypt with AES-256-CBC
                              (IV prepended, PIN-derived 32-byte key)
                              → Save as filename.ext.enc
                              → Original deleted
                              → Metadata stored in Odoo (is_secret=true)

To View → Enter PIN → Decrypt to memory → Display → Never written to disk
```

- Stored in hidden `.sc_vault/` inside app's private documents directory
- Inaccessible to other apps, not visible in gallery
- PIN stored in platform secure storage (Android Keystore / iOS Secure Enclave)

---

## 👤 Admin User Detail Screen

Tapping a user in the **Users** tab shows `UserDetailScreen` with 4 tabs:

| Tab         | Shows                                                            |
|-------------|------------------------------------------------------------------|
| Info        | Name, phone, email, city/country, joined date, user ID, role    |
| Social      | All 4 platforms — found/not found, handle, link to open         |
| Media       | All normal photos/videos for that user                          |
| Secret 🔒   | All encrypted vault files (admin privilege)                     |

---

## 🌐 REST API Endpoints

### Public
| POST `/api/social_connect/register` | Register new user |
| POST `/api/social_connect/login`    | Login, returns session_id |

### Authenticated (Cookie or Bearer)
| GET  `/api/social_connect/profile`     | Own profile |
| POST `/api/social_connect/lookup`      | Social platform search |
| POST `/api/social_connect/permissions` | Update device permissions |
| POST `/api/social_connect/media/upload`| Upload image/video (multipart) |
| GET  `/api/social_connect/media/list`  | List own media |
| POST `/api/social_connect/logout`      | Clear session |

### Admin Only
| GET `/api/social_connect/users`          | All users (paginated) |
| GET `/api/social_connect/user/{id}`      | Full user detail |
| GET `/api/social_connect/media/list?user_id=X&secret_only=true` | User's vault |

---

## 🛠️ Tech Stack

| Layer      | Technology                                      |
|------------|-------------------------------------------------|
| Mobile     | Flutter 3.x (Dart)                              |
| State      | Riverpod 2.x                                    |
| Navigation | GoRouter                                        |
| HTTP       | Dio (auto-auth interceptor + 401 token refresh) |
| Secure KV  | flutter_secure_storage                          |
| Camera     | camera + image_picker                           |
| Encryption | AES-256-CBC (encrypt package)                   |
| Backend    | Odoo 18 Enterprise (Python)                     |
| DB         | PostgreSQL via Odoo ORM                         |
| Files      | Odoo ir.attachment                              |

---

## ⚠️ Production Checklist

- [ ] HTTPS URL in `constants.dart`
- [ ] Real `oauthClientId` from Odoo
- [ ] Real social platform API integrations (Facebook Graph, LinkedIn REST, etc.)
- [ ] SSL pinning in Dio interceptor
- [ ] Stronger vault key derivation (PBKDF2 instead of simple PIN pad)
- [ ] Push notification token registration
- [ ] Test permission flows on Android 12+ and iOS 16+
