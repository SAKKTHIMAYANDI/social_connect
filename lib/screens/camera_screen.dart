// ── lib/screens/camera_screen.dart ───────────────────────────────────────────
//
// Full-screen camera with:
//  • Photo capture
//  • Video recording with duration counter
//  • Front/rear camera toggle
//  • Flash toggle
//  • Secret vault toggle (saves encrypted)
//  • Pinch-to-zoom
// ─────────────────────────────────────────────────────────────────────────────
import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/media_vault_service.dart';
import '../models/models.dart';

class CameraScreen extends StatefulWidget {
  final int ownerId;
  const CameraScreen({super.key, required this.ownerId});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];

  bool _isVideoMode    = false;
  bool _isRecording    = false;
  bool _saveToSecret   = false;
  bool _flashOn        = false;
  int  _cameraIndex    = 0;

  Duration _recordDuration = Duration.zero;
  Timer?   _recordTimer;

  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _currentZoom = 1.0;
  double _baseZoom    = 1.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCameras();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_controller == null || !_controller!.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _controller?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera(_cameras[_cameraIndex]);
    }
  }

  Future<void> _initCameras() async {
    _cameras = await availableCameras();
    if (_cameras.isNotEmpty) await _initCamera(_cameras[0]);
  }

  Future<void> _initCamera(CameraDescription cam) async {
    _controller = CameraController(cam, ResolutionPreset.high, enableAudio: true);
    try {
      await _controller!.initialize();
      _minZoom = await _controller!.getMinZoomLevel();
      _maxZoom = await _controller!.getMaxZoomLevel();
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('Camera init error: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recordTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _toggleCamera() async {
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    await _initCamera(_cameras[_cameraIndex]);
  }

  Future<void> _toggleFlash() async {
    _flashOn = !_flashOn;
    await _controller?.setFlashMode(_flashOn ? FlashMode.torch : FlashMode.off);
    setState(() {});
  }

  Future<void> _captureOrRecord() async {
    if (_isVideoMode) {
      if (_isRecording) {
        await _stopRecording();
      } else {
        await _startRecording();
      }
    } else {
      await _capturePhoto();
    }
  }

  Future<void> _capturePhoto() async {
    final item = await mediaVaultService.capturePhoto(
      saveToSecret: _saveToSecret,
      ownerId: widget.ownerId,
    );
    if (item != null && mounted) {
      _showSuccess(item);
    }
  }

  Future<void> _startRecording() async {
    await _controller?.startVideoRecording();
    setState(() {
      _isRecording     = true;
      _recordDuration  = Duration.zero;
    });
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _recordDuration += const Duration(seconds: 1));
    });
  }

  Future<void> _stopRecording() async {
    _recordTimer?.cancel();
    final xFile = await _controller?.stopVideoRecording();
    setState(() { _isRecording = false; _recordDuration = Duration.zero; });

    if (xFile != null) {
      // Use media vault service to process the file
      final item = await mediaVaultService.captureVideo(
        saveToSecret: _saveToSecret,
        ownerId: widget.ownerId,
      );
      if (item != null && mounted) _showSuccess(item);
    }
  }

  void _onPinchUpdate(ScaleUpdateDetails d) {
    final newZoom = (_baseZoom * d.scale).clamp(_minZoom, _maxZoom);
    setState(() => _currentZoom = newZoom);
    _controller?.setZoomLevel(newZoom);
  }

  void _showSuccess(MediaItem item) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: const Color(0xFF1C1C27),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Row(children: [
        Icon(
          item.isSecret ? Icons.lock_rounded : Icons.check_circle_rounded,
          color: item.isSecret ? const Color(0xFFFC5C7D) : const Color(0xFF25D366),
        ),
        const SizedBox(width: 10),
        Text(
          item.isSecret ? 'Saved to Secret Vault 🔒' : 'Saved to Media Library',
          style: const TextStyle(color: Color(0xFFF0F0FF)),
        ),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isReady = _controller?.value.isInitialized ?? false;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Camera Preview ──────────────────────────────────────────────
          if (isReady)
            GestureDetector(
              onScaleStart:  (d) => _baseZoom = _currentZoom,
              onScaleUpdate: _onPinchUpdate,
              child: SizedBox.expand(
                child: CameraPreview(_controller!),
              ),
            )
          else
            const Center(child: CircularProgressIndicator(color: Color(0xFF7C5CFC))),

          // ── Top bar ─────────────────────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  // Back
                  _CircleBtn(
                    icon: Icons.arrow_back_ios_new_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                  const Spacer(),

                  // Recording duration
                  if (_isRecording) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.fiber_manual_record, color: Colors.white, size: 10),
                        const SizedBox(width: 6),
                        Text(
                          '${_recordDuration.inMinutes.toString().padLeft(2, '0')}:'
                          '${(_recordDuration.inSeconds % 60).toString().padLeft(2, '0')}',
                          style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ]),
                    ),
                    const Spacer(),
                  ],

                  // Flash
                  _CircleBtn(
                    icon: _flashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                    onTap: _toggleFlash,
                    active: _flashOn,
                  ),
                  const SizedBox(width: 8),
                  // Flip camera
                  _CircleBtn(
                    icon: Icons.flip_camera_ios_rounded,
                    onTap: _toggleCamera,
                  ),
                ],
              ),
            ),
          ),

          // ── Bottom Controls ─────────────────────────────────────────────
          Positioned(
            bottom: 0, left: 0, right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black.withOpacity(0.8), Colors.transparent],
                ),
              ),
              child: Column(children: [
                // ── Secret Vault Toggle ──────────────────────────────────
                GestureDetector(
                  onTap: () => setState(() => _saveToSecret = !_saveToSecret),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: _saveToSecret
                          ? const Color(0xFFFC5C7D).withOpacity(0.2)
                          : Colors.white.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: _saveToSecret
                            ? const Color(0xFFFC5C7D).withOpacity(0.6)
                            : Colors.white.withOpacity(0.2),
                      ),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(
                        _saveToSecret ? Icons.lock_rounded : Icons.lock_open_rounded,
                        color: _saveToSecret ? const Color(0xFFFC5C7D) : Colors.white60,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _saveToSecret ? 'Secret Vault' : 'Normal',
                        style: TextStyle(
                          color: _saveToSecret ? const Color(0xFFFC5C7D) : Colors.white60,
                          fontSize: 13, fontWeight: FontWeight.w700,
                        ),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: 20),

                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  // ── Mode toggle ──────────────────────────────────────
                  _ModeToggle(
                    isVideo:  _isVideoMode,
                    onChanged: (v) => setState(() => _isVideoMode = v),
                  ),

                  // ── Shutter / Record ─────────────────────────────────
                  GestureDetector(
                    onTap: isReady ? _captureOrRecord : null,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 80, height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        color: _isRecording
                            ? Colors.red.withOpacity(0.8)
                            : _saveToSecret
                                ? const Color(0xFFFC5C7D).withOpacity(0.3)
                                : Colors.white.withOpacity(0.15),
                      ),
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: _isRecording ? 28 : 60,
                          height: _isRecording ? 28 : 60,
                          decoration: BoxDecoration(
                            color: _isVideoMode
                                ? (_isRecording ? Colors.white : Colors.red)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(_isRecording ? 6 : 100),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // ── Zoom indicator ────────────────────────────────────
                  Container(
                    width: 52, height: 52,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(
                        '${_currentZoom.toStringAsFixed(1)}×',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      const Icon(Icons.zoom_in_rounded, color: Colors.white60, size: 14),
                    ]),
                  ),
                ]),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon; final VoidCallback onTap; final bool active;
  const _CircleBtn({required this.icon, required this.onTap, this.active = false});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 42, height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? const Color(0xFF7C5CFC).withOpacity(0.5) : Colors.black.withOpacity(0.4),
      ),
      child: Icon(icon, color: Colors.white, size: 20),
    ),
  );
}

class _ModeToggle extends StatelessWidget {
  final bool isVideo; final ValueChanged<bool> onChanged;
  const _ModeToggle({required this.isVideo, required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
    width: 52, height: 52,
    decoration: BoxDecoration(
      color: Colors.black.withOpacity(0.4),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      GestureDetector(
        onTap: () => onChanged(false),
        child: Icon(Icons.camera_alt_rounded,
            color: !isVideo ? Colors.white : Colors.white38, size: 20),
      ),
      const SizedBox(height: 4),
      GestureDetector(
        onTap: () => onChanged(true),
        child: Icon(Icons.videocam_rounded,
            color: isVideo ? Colors.red : Colors.white38, size: 20),
      ),
    ]),
  );
}
