// ── lib/services/media_vault_service.dart ────────────────────────────────────
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:encrypt/encrypt.dart' as enc;
import 'package:uuid/uuid.dart';

import '../constants.dart';
import '../models/models.dart';
import 'api_service.dart';

class MediaVaultService {
  final _picker  = ImagePicker();
  final _storage = const FlutterSecureStorage();
  final _uuid    = const Uuid();
  enc.Key? _encKey;

  // ─── Permissions ───────────────────────────────────────────────────────────

  Future<DevicePermissions> checkPermissions() async {
    final cam   = await ph.Permission.camera.status;
    final mic   = await ph.Permission.microphone.status;
    final photo = await ph.Permission.photos.status;
    final store = await ph.Permission.storage.status;
    return DevicePermissions(
      camera:     cam.isGranted,
      microphone: mic.isGranted,
      photos:     photo.isGranted,
      storage:    store.isGranted,
    );
  }

  Future<DevicePermissions> requestPermissions() async {
    final statuses = await [
      ph.Permission.camera,
      ph.Permission.microphone,
      ph.Permission.photos,
      ph.Permission.storage,
    ].request();

    return DevicePermissions(
      camera:     statuses[ph.Permission.camera]?.isGranted     ?? false,
      microphone: statuses[ph.Permission.microphone]?.isGranted ?? false,
      photos:     statuses[ph.Permission.photos]?.isGranted     ?? false,
      storage:    statuses[ph.Permission.storage]?.isGranted    ?? false,
    );
  }

  // ─── Camera ────────────────────────────────────────────────────────────────

  Future<MediaItem?> capturePhoto({bool saveToSecret = false, int? ownerId}) async {
    final xFile = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 92,
    );
    if (xFile == null) return null;
    return _processFile(File(xFile.path), MediaType.image, saveToSecret, ownerId);
  }

  Future<MediaItem?> captureVideo({bool saveToSecret = false, int? ownerId}) async {
    final xFile = await _picker.pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(minutes: 10),
    );
    if (xFile == null) return null;
    return _processFile(File(xFile.path), MediaType.video, saveToSecret, ownerId);
  }

  // ─── Gallery ───────────────────────────────────────────────────────────────

  Future<List<MediaItem>> pickFromGallery({
    bool saveToSecret = false,
    int? ownerId,
  }) async {
    final List<XFile> files = await _picker.pickMultipleMedia();
    final items = <MediaItem>[];
    for (final xf in files) {
      final ext = p.extension(xf.path).toLowerCase().replaceAll('.', '');
      final isVideo = ['mp4', 'mov', 'avi', 'mkv'].contains(ext);
      final item = await _processFile(
        File(xf.path),
        isVideo ? MediaType.video : MediaType.image,
        saveToSecret,
        ownerId,
      );
      if (item != null) items.add(item);
    }
    return items;
  }

  // ─── Internal ─────────────────────────────────────────────────────────────

  Future<MediaItem?> _processFile(
    File source, MediaType type, bool isSecret, int? ownerId,
  ) async {
    final id  = _uuid.v4();
    final ext = p.extension(source.path);

    if (isSecret) {
      final vaultDir  = await _getVaultDir();
      final destPath  = p.join(vaultDir.path, '$id$ext.enc');
      final bytes     = await source.readAsBytes();
      final encrypted = await _encrypt(bytes);
      await File(destPath).writeAsBytes(encrypted);
      await source.delete();
      return MediaItem(
        id: id, localPath: destPath, type: type,
        isSecret: true, capturedAt: DateTime.now(),
        fileSizeBytes: encrypted.length, ownerId: ownerId,
      );
    } else {
      final mediaDir = await _getNormalDir();
      final destPath = p.join(mediaDir.path, '$id$ext');
      await source.copy(destPath);
      await source.delete();
      return MediaItem(
        id: id, localPath: destPath, type: type,
        isSecret: false, capturedAt: DateTime.now(),
        fileSizeBytes: await File(destPath).length(), ownerId: ownerId,
      );
    }
  }

  Future<List<MediaItem>> listNormalMedia() async {
    final dir   = await _getNormalDir();
    final files = dir.listSync().whereType<File>()
        .where((f) => !f.path.endsWith('.enc')).toList();
    return files.map((f) {
      final ext = p.extension(f.path).toLowerCase();
      return MediaItem(
        id: p.basenameWithoutExtension(f.path), localPath: f.path,
        type: ['.mp4', '.mov', '.avi'].contains(ext) ? MediaType.video : MediaType.image,
        isSecret: false, capturedAt: f.statSync().modified,
        fileSizeBytes: f.lengthSync(),
      );
    }).toList()..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
  }

  Future<List<MediaItem>> listSecretMedia() async {
    final dir   = await _getVaultDir();
    final files = dir.listSync().whereType<File>()
        .where((f) => f.path.endsWith('.enc')).toList();
    return files.map((f) {
      final nameNoEnc = p.basenameWithoutExtension(f.path);
      final ext = p.extension(nameNoEnc).toLowerCase();
      return MediaItem(
        id: p.basenameWithoutExtension(nameNoEnc), localPath: f.path,
        type: ['.mp4', '.mov', '.avi'].contains(ext) ? MediaType.video : MediaType.image,
        isSecret: true, capturedAt: f.statSync().modified,
        fileSizeBytes: f.lengthSync(),
      );
    }).toList()..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
  }

  Future<Uint8List> decryptFileBytes(String encPath) async {
    final bytes = await File(encPath).readAsBytes();
    return _decrypt(bytes);
  }

  Future<void> deleteMedia(MediaItem item) async {
    final f = File(item.localPath);
    if (await f.exists()) await f.delete();
  }

  Future<String> uploadToOdoo(MediaItem item) async {
    File fileToUpload;
    bool deleteTmp = false;
    if (item.isSecret) {
      final bytes = await decryptFileBytes(item.localPath);
      final tmp   = File(p.join((await getTemporaryDirectory()).path, '${item.id}_tmp'));
      await tmp.writeAsBytes(bytes);
      fileToUpload = tmp;
      deleteTmp    = true;
    } else {
      fileToUpload = File(item.localPath);
    }
    try {
      return await apiService.uploadMedia(
        file: fileToUpload, isSecret: item.isSecret,
        ownerId: item.ownerId ?? 0, mediaType: item.type.name,
      );
    } finally {
      if (deleteTmp) await fileToUpload.delete();
    }
  }

  // ─── PIN ──────────────────────────────────────────────────────────────────

  Future<bool> hasSecretPin() async {
    final pin = await _storage.read(key: AppConfig.keySecretPin);
    return pin != null && pin.isNotEmpty;
  }

  Future<void> setSecretPin(String pin) async {
    await _storage.write(key: AppConfig.keySecretPin, value: pin);
    _encKey = null;
  }

  Future<bool> verifySecretPin(String pin) async {
    final stored = await _storage.read(key: AppConfig.keySecretPin);
    return stored == pin;
  }

  // ─── Encryption ───────────────────────────────────────────────────────────

  Future<enc.Key> _getEncKey() async {
    if (_encKey != null) return _encKey!;
    String? rawPin = await _storage.read(key: AppConfig.keySecretPin);
    rawPin ??= 'default_sc_vault_key_32chars!!';
    final padded = rawPin.padRight(32, '0').substring(0, 32);
    _encKey = enc.Key.fromUtf8(padded);
    return _encKey!;
  }

  Future<Uint8List> _encrypt(Uint8List data) async {
    final key = await _getEncKey();
    final iv  = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encryptBytes(data, iv: iv);
    return Uint8List.fromList([...iv.bytes, ...encrypted.bytes]);
  }

  Future<Uint8List> _decrypt(Uint8List data) async {
    final key = await _getEncKey();
    final iv  = enc.IV(Uint8List.fromList(data.sublist(0, 16)));
    final body = enc.Encrypted(Uint8List.fromList(data.sublist(16)));
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    return Uint8List.fromList(encrypter.decryptBytes(body, iv: iv));
  }

  Future<Directory> _getNormalDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir  = Directory(p.join(base.path, 'sc_media'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<Directory> _getVaultDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir  = Directory(p.join(base.path, AppConfig.secretFolderName));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }
}

final mediaVaultService = MediaVaultService();