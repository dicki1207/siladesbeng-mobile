import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/verification_guard.dart';
import 'package:siladesbeng_mobile/services/kyc_service.dart';
import 'package:siladesbeng_mobile/widgets/animated_success_dialog.dart';

class CameraRecordingPage extends StatefulWidget {
  final int? kycId;
  final String? nik;
  final String? name;
  final String? address;
  final String? rtRw;
  final String? kecamatan;
  final String? desa;

  const CameraRecordingPage({
    super.key,
    required this.kycId,
    this.nik,
    this.name,
    this.address,
    this.rtRw,
    this.kecamatan,
    this.desa,
  });

  @override
  State<CameraRecordingPage> createState() => _CameraRecordingPageState();
}

class _CameraRecordingPageState extends State<CameraRecordingPage>
    with TickerProviderStateMixin {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  String? _cameraError;

  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableContours: false,
      enableLandmarks: false,
      enableClassification: true,
      enableTracking: true,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  bool _isProcessingImage = false;
  bool _isRecording = false;

  // Tahap Liveness Kamera Aktif:
  // 0: Posisikan Wajah (Hadap Lurus)
  // 1: Tolehkan Kepala Pertama (Kanan / Kiri)
  // 2: Tolehkan ke Arah Sebaliknya
  // 3: Kedipkan Kedua Mata
  // 4: Tahan Wajah - Pemindaian Cahaya Layar (Screen Flash)
  // 5: Selesai -> Tangkap frame wajah terverifikasi & kirim ke server
  int _livenessStep = 0;
  bool _isFaceInstructionSuccess = false;
  int? _firstTurnSign;

  static const double _centerMaxAngle = 8.0;
  static const double _rollMaxAngle = 15.0;
  static const double _turnMinAngle = 12.0;
  static const double _blinkThreshold = 0.45;
  static const double _eyeOpenThreshold = 0.65;

  static const Duration _minStepDuration = Duration(milliseconds: 700);
  static const Duration _stepTimeout = Duration(seconds: 25);
  static const Duration _faceLostLimit = Duration(seconds: 3);

  Duration get _holdDurationForStep {
    switch (_livenessStep) {
      case 0:
        return const Duration(milliseconds: 600);
      case 1:
      case 2:
        return const Duration(milliseconds: 250);
      case 4:
        return const Duration(milliseconds: 1200);
      default:
        return Duration.zero;
    }
  }

  DateTime _stepStartedAt = DateTime.now();
  DateTime? _conditionSince;
  DateTime? _faceLostSince;
  bool _eyesSeenOpen = false;
  double? _stepMetric;
  final List<Map<String, dynamic>> _stepLog = [];

  Timer? _flashSequenceTimer;
  int _activeFlashColorIndex = 0;
  final List<Color> _flashColorSequence = [];
  final List<String> _flashColorNames = [];
  final List<double> _flashLuminanceSamples = [];
  double _currentFrameBrightness = 0.0;
  double _lastFaceGeometryRatio = 0.0;
  double _photometricDelta = 0.0;

  bool _faceDetected = false;
  String? _brightnessWarning;
  String? _facePositionWarning;
  bool _isTorchOn = false;

  final KycService _kycService = KycService();
  bool _isUploadingFace = false;

  late AnimationController _scannerAnimController;
  late AnimationController _pulseAnimController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _initializeCamera(useFrontCamera: true);
  }

  void _initAnimations() {
    _scannerAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _pulseAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.98, end: 1.03).animate(
      CurvedAnimation(parent: _pulseAnimController, curve: Curves.easeInOut),
    );
  }

  Future<void> _deleteTempFileSafe(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final lower = path.toLowerCase();
      if (lower.contains('cache') ||
          lower.contains('temp') ||
          lower.contains('cap') ||
          lower.contains('scaled_')) {
        final f = File(path);
        if (await f.exists()) {
          await f.delete();
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleTorch() async {
    final bool nextState = !_isTorchOn;
    setState(() => _isTorchOn = nextState);
    HapticFeedback.lightImpact();

    try {
      if (_cameraController != null && _cameraController!.value.isInitialized) {
        await _cameraController!.setFlashMode(
          nextState ? FlashMode.torch : FlashMode.off,
        );
      }
    } catch (e) {
      debugPrint('Hardware torch flash tidak tersedia pada lensa ini: $e');
    }
  }

  Future<void> _initializeCamera({bool useFrontCamera = true}) async {
    try {
      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        if (mounted) {
          setState(
            () => _cameraError = 'Kamera tidak ditemukan di perangkat ini.',
          );
        }
        return;
      }

      CameraDescription? selectedCamera;
      for (final camera in _cameras!) {
        if (useFrontCamera &&
            camera.lensDirection == CameraLensDirection.front) {
          selectedCamera = camera;
          break;
        } else if (!useFrontCamera &&
            camera.lensDirection == CameraLensDirection.back) {
          selectedCamera = camera;
          break;
        }
      }

      selectedCamera ??= _cameras!.first;

      await _cameraController?.dispose();

      _cameraController = CameraController(
        selectedCamera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );

      await _cameraController!.initialize();
      if (mounted) {
        setState(() {
          _isCameraInitialized = true;
          _cameraError = null;
        });

        await _startLivenessDetection();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraError = 'Gagal mengakses kamera depan: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _flashSequenceTimer?.cancel();
    if (_isTorchOn) {
      try {
        _cameraController?.setFlashMode(FlashMode.off);
      } catch (_) {}
    }
    _scannerAnimController.dispose();
    _pulseAnimController.dispose();
    try {
      if (_cameraController?.value.isStreamingImages == true) {
        _cameraController?.stopImageStream();
      }
    } catch (_) {}
    _cameraController?.dispose();
    _faceDetector.close();
    super.dispose();
  }

  void _initScreenFlashSequence() {
    _flashSequenceTimer?.cancel();
    _flashColorSequence.clear();
    _flashColorNames.clear();
    _flashLuminanceSamples.clear();
    _activeFlashColorIndex = 0;

    final List<MapEntry<String, Color>> palette = [
      const MapEntry('MERAH', Color(0xFFEF4444)),
      const MapEntry('HIJAU', Color(0xFF10B981)),
      const MapEntry('BIRU', Color(0xFF3B82F6)),
      const MapEntry('PUTIH', Color(0xFFFFFFFF)),
    ]..shuffle(math.Random());

    for (final entry in palette) {
      _flashColorNames.add(entry.key);
      _flashColorSequence.add(entry.value);
    }

    _flashSequenceTimer = Timer.periodic(const Duration(milliseconds: 300), (
      timer,
    ) {
      if (!mounted || !_isRecording || _livenessStep != 4) {
        timer.cancel();
        return;
      }
      setState(() {
        _activeFlashColorIndex =
            (_activeFlashColorIndex + 1) % _flashColorSequence.length;
      });
    });
  }

  Color? get _currentScreenFlashColor {
    if (_livenessStep == 4 &&
        !_isFaceInstructionSuccess &&
        _flashColorSequence.isNotEmpty) {
      return _flashColorSequence[_activeFlashColorIndex %
          _flashColorSequence.length];
    }
    return null;
  }

  Future<void> _stopStreamSafely() async {
    _flashSequenceTimer?.cancel();
    if (mounted) {
      setState(() => _isRecording = false);
    } else {
      _isRecording = false;
    }
    try {
      if (_cameraController != null &&
          _cameraController!.value.isInitialized &&
          _cameraController!.value.isStreamingImages) {
        await _cameraController!.stopImageStream();
      }
    } catch (e) {
      debugPrint('Stop stream info: $e');
    }
  }

  Future<void> _startLivenessDetection() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }
    if (_isRecording || _isUploadingFace) return;

    setState(() {
      _isRecording = true;
      _livenessStep = 0;
      _isFaceInstructionSuccess = false;
      _firstTurnSign = null;
      _faceDetected = false;
      _facePositionWarning = null;
    });
    _stepLog.clear();
    _flashLuminanceSamples.clear();
    _faceLostSince = null;
    _beginStep();

    try {
      if (!_cameraController!.value.isStreamingImages) {
        await _cameraController!.startImageStream((CameraImage image) {
          if (_isProcessingImage || !_isRecording) return;
          _isProcessingImage = true;
          _processCameraImage(image);
        });
      }
    } catch (e) {
      debugPrint('Error starting image stream: $e');
      if (mounted) {
        setState(() => _isRecording = false);
      }
    }
  }

  InputImageRotation _getImageRotation(CameraDescription camera) {
    if (Platform.isAndroid) {
      final int sensorOrientation = camera.sensorOrientation;
      final orientations = {
        0: InputImageRotation.rotation0deg,
        90: InputImageRotation.rotation90deg,
        180: InputImageRotation.rotation180deg,
        270: InputImageRotation.rotation270deg,
      };
      return orientations[sensorOrientation] ?? InputImageRotation.rotation0deg;
    }
    return InputImageRotation.rotation0deg;
  }

  void _processCameraImage(CameraImage image) async {
    try {
      if (_isRecording &&
          !_isFaceInstructionSuccess &&
          DateTime.now().difference(_stepStartedAt) > _stepTimeout) {
        _restartLiveness('Waktu habis. Silakan ikuti instruksi kembali.');
      }

      if (image.planes.isNotEmpty) {
        final Uint8List yPlane = image.planes[0].bytes;
        int sum = 0;
        int sampleCount = 0;
        for (int i = 0; i < yPlane.length; i += 120) {
          sum += yPlane[i];
          sampleCount++;
        }

        if (sampleCount > 0) {
          final double avgBrightness = sum / sampleCount;
          _currentFrameBrightness = avgBrightness;
          String? warning;
          if (_livenessStep != 4) {
            if (avgBrightness < 35) {
              warning = _isTorchOn
                  ? 'Dekatkan wajah ke arah layar'
                  : 'Kurang Cahaya: Ketuk senter di kanan atas';
            } else if (avgBrightness > 225) {
              warning = 'Terlalu Silau: Hindari cahaya lampu langsung';
            }
          }

          if (_brightnessWarning != warning && mounted) {
            setState(() => _brightnessWarning = warning);
          }
        }
      }

      final Uint8List bytes = image.planes[0].bytes;
      final Size imageSize = Size(
        image.width.toDouble(),
        image.height.toDouble(),
      );

      final camera = _cameras!.firstWhere(
        (cam) => cam.lensDirection == CameraLensDirection.front,
        orElse: () => _cameras!.first,
      );

      final InputImageRotation imageRotation = _getImageRotation(camera);
      final inputImageFormat = InputImageFormatValue.fromRawValue(
        image.format.raw,
      );
      if (inputImageFormat == null) {
        _isProcessingImage = false;
        return;
      }

      final metadata = InputImageMetadata(
        size: imageSize,
        rotation: imageRotation,
        format: inputImageFormat,
        bytesPerRow: image.planes[0].bytesPerRow,
      );

      final inputImage = InputImage.fromBytes(bytes: bytes, metadata: metadata);
      final faces = await _faceDetector.processImage(inputImage);

      if (mounted) {
        final double minFaceSize = imageSize.width * 0.16;
        final bigFaces = faces
            .where(
              (f) =>
                  f.boundingBox.width >= minFaceSize &&
                  f.boundingBox.height >= minFaceSize,
            )
            .toList();

        if (faces.isEmpty) {
          _conditionSince = null;
          _faceLostSince ??= DateTime.now();
          if (_isRecording &&
              _livenessStep > 0 &&
              !_isFaceInstructionSuccess &&
              DateTime.now().difference(_faceLostSince!) > _faceLostLimit) {
            _restartLiveness('Wajah keluar dari bingkai. Ulangi dari awal.');
          } else if (_faceDetected || _facePositionWarning == null) {
            setState(() {
              _faceDetected = false;
              _facePositionWarning = 'Posisikan wajah di dalam lingkaran';
            });
          }
        } else {
          _faceLostSince = null;
          if (!_faceDetected) setState(() => _faceDetected = true);

          if (bigFaces.isEmpty) {
            _conditionSince = null;
            if (_facePositionWarning != 'Dekatkan wajah ke kamera') {
              setState(() => _facePositionWarning = 'Dekatkan wajah ke kamera');
            }
          } else if (bigFaces.length > 1) {
            _conditionSince = null;
            const msg = 'Pastikan hanya satu wajah di dalam bingkai';
            if (_facePositionWarning != msg) {
              setState(() => _facePositionWarning = msg);
            }
          } else {
            if (_facePositionWarning != null) {
              setState(() => _facePositionWarning = null);
            }
            if (_isRecording) {
              final Face detectedFace = bigFaces.first;
              _lastFaceGeometryRatio =
                  (detectedFace.boundingBox.width *
                      detectedFace.boundingBox.height) /
                  (imageSize.width * imageSize.height);
              _evaluateLiveness(detectedFace);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error Face Detection: $e');
    } finally {
      if (mounted) {
        _isProcessingImage = false;
      }
    }
  }

  void _beginStep() {
    _stepStartedAt = DateTime.now();
    _conditionSince = null;
    _eyesSeenOpen = false;
    _stepMetric = null;
    if (_livenessStep == 4) {
      _initScreenFlashSequence();
    } else {
      _flashSequenceTimer?.cancel();
    }
  }

  void _restartLiveness(String message) {
    if (!mounted) return;
    _flashSequenceTimer?.cancel();
    setState(() {
      _livenessStep = 0;
      _isFaceInstructionSuccess = false;
      _firstTurnSign = null;
    });
    _stepLog.clear();
    _flashLuminanceSamples.clear();
    _faceLostSince = null;
    _beginStep();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  void _evaluateLiveness(Face face) {
    if (!_isRecording || _isFaceInstructionSuccess) return;

    final now = DateTime.now();
    final double? yaw = face.headEulerAngleY;
    final double? pitch = face.headEulerAngleX;
    final double? roll = face.headEulerAngleZ;

    bool conditionMet = false;
    bool instant = false;

    if (_livenessStep == 0) {
      if (yaw != null && pitch != null && roll != null) {
        conditionMet =
            yaw.abs() < _centerMaxAngle &&
            pitch.abs() < _centerMaxAngle &&
            roll.abs() < _rollMaxAngle;
        _stepMetric = math.max(yaw.abs(), pitch.abs());
      }
    } else if (_livenessStep == 1) {
      if (yaw != null && yaw.abs() > _turnMinAngle) {
        conditionMet = true;
        _stepMetric = math.max(_stepMetric ?? 0, yaw.abs());
      }
    } else if (_livenessStep == 2) {
      if (yaw != null && yaw.abs() > _turnMinAngle && _firstTurnSign != null) {
        final int currentSign = yaw > 0 ? 1 : -1;
        if (currentSign != _firstTurnSign) {
          conditionMet = true;
          _stepMetric = math.max(_stepMetric ?? 0, yaw.abs());
        }
      }
    } else if (_livenessStep == 3) {
      final eyes = [
        face.leftEyeOpenProbability,
        face.rightEyeOpenProbability,
      ].whereType<double>().toList();
      if (eyes.isNotEmpty && yaw != null && yaw.abs() < _turnMinAngle) {
        final double avg = eyes.reduce((a, b) => a + b) / eyes.length;
        if (avg > _eyeOpenThreshold) {
          _eyesSeenOpen = true;
        } else if (_eyesSeenOpen && avg < _blinkThreshold) {
          conditionMet = true;
          instant = true;
          _stepMetric = math.min(_stepMetric ?? avg, avg);
        }
      }
    } else if (_livenessStep == 4) {
      if (yaw != null &&
          pitch != null &&
          yaw.abs() < _turnMinAngle &&
          pitch.abs() < _turnMinAngle) {
        conditionMet = true;
        if (_currentFrameBrightness > 0) {
          _flashLuminanceSamples.add(_currentFrameBrightness);
          if (_flashLuminanceSamples.length >= 2) {
            final double minLum = _flashLuminanceSamples.reduce(math.min);
            final double maxLum = _flashLuminanceSamples.reduce(math.max);
            _photometricDelta = maxLum - minLum;
            _stepMetric = _photometricDelta > 0
                ? _photometricDelta
                : _currentFrameBrightness;
          } else {
            _stepMetric = _currentFrameBrightness;
          }
        }
      }
    }

    if (!conditionMet) {
      _conditionSince = null;
      return;
    }

    _conditionSince ??= now;
    final Duration held = now.difference(_conditionSince!);
    if (held < (instant ? Duration.zero : _holdDurationForStep)) return;
    if (!instant && now.difference(_stepStartedAt) < _minStepDuration) return;

    _completeStep(yaw);
  }

  void _completeStep(double? yaw) {
    HapticFeedback.mediumImpact();

    if (_livenessStep == 1) {
      _firstTurnSign = (yaw ?? 0) > 0 ? 1 : -1;
    }
    _stepLog.add({
      'step': _livenessStep,
      'duration_ms': DateTime.now().difference(_stepStartedAt).inMilliseconds,
      'metric': _stepMetric == null
          ? null
          : double.parse(_stepMetric!.toStringAsFixed(2)),
    });
    _conditionSince = null;

    setState(() => _isFaceInstructionSuccess = true);

    Future.delayed(const Duration(milliseconds: 900), () async {
      if (!mounted || !_isRecording) return;

      final int nextStep = _livenessStep + 1;
      setState(() {
        _isFaceInstructionSuccess = false;
        _livenessStep = nextStep;
      });
      _beginStep();

      if (nextStep >= 5) {
        await _stopStreamSafely();
        await _captureAndSubmitLivenessFace();
      }
    });
  }

  Future<void> _captureAndSubmitLivenessFace() async {
    if (!mounted) return;
    setState(() => _isUploadingFace = true);
    HapticFeedback.heavyImpact();

    String? capturedFacePath;
    try {
      await Future.delayed(const Duration(milliseconds: 180));
      if (_cameraController == null ||
          !_cameraController!.value.isInitialized) {
        throw Exception('Kamera belum siap mengambil foto wajah.');
      }

      final XFile capturedPhoto = await _cameraController!.takePicture();
      capturedFacePath = capturedPhoto.path;

      final String timestampIso = DateTime.now().toIso8601String();
      final List<Map<String, dynamic>> stepsSnapshot =
          List<Map<String, dynamic>>.from(_stepLog);
      final List<String> flashNonceSnapshot = List<String>.from(
        _flashColorNames,
      );
      final double geometryRatio = double.parse(
        _lastFaceGeometryRatio.toStringAsFixed(4),
      );
      final double photometricDeltaVal = double.parse(
        _photometricDelta.toStringAsFixed(2),
      );

      final String rawDigestInput = json.encode({
        'kyc_id': widget.kycId,
        'nik': widget.nik ?? '',
        'timestamp': timestampIso,
        'steps': stepsSnapshot,
        'flash_color_nonce': flashNonceSnapshot,
        'photometric_delta': photometricDeltaVal,
        'face_geometry_ratio': geometryRatio,
      });
      final String sessionDigest = sha256
          .convert(utf8.encode(rawDigestInput))
          .toString();

      await _submitToBackend(
        faceImagePath: capturedFacePath,
        faceData: [
          {
            'timestamp': timestampIso,
            'status': 'liveness_camera_captured',
            'liveness_mode': 'active_motion_and_screen_flash',
            'session_digest': sessionDigest,
            'flash_color_nonce': flashNonceSnapshot,
            'photometric_reflection_delta': photometricDeltaVal,
            'face_geometry_ratio': geometryRatio,
            'steps': stepsSnapshot,
          },
        ],
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingFace = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pengambilan foto kamera terkendala. Silakan gunakan tombol Unggah Foto Selfie.',
          ),
          backgroundColor: Colors.orange[800],
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _openManualSelfieSheet();
    } finally {
      await _deleteTempFileSafe(capturedFacePath);
      _wipeBiometricBuffers();
    }
  }

  void _wipeBiometricBuffers() {
    _stepLog.clear();
    _flashLuminanceSamples.clear();
    _flashColorSequence.clear();
    _flashColorNames.clear();
    _currentFrameBrightness = 0.0;
    _photometricDelta = 0.0;
  }

  Future<void> _openManualSelfieSheet() async {
    await _stopStreamSafely();
    if (!mounted) return;

    final ImageSource? chosenSource = await showModalBottomSheet<ImageSource>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                ),
                SizedBox(height: 18.h),
                Text(
                  'Alternatif Foto Selfie Wajah',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6.h),
                Text(
                  'Gunakan opsi ini jika pemindaian kamera otomatis buram atau kurang cahaya. Pastikan wajah menghadap depan tanpa masker atau kacamata gelap.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12.sp,
                    height: 1.4,
                  ),
                ),
                SizedBox(height: 20.h),
                ElevatedButton.icon(
                  onPressed: () => Navigator.pop(sheetCtx, ImageSource.camera),
                  icon: const Icon(
                    Icons.camera_front_rounded,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Ambil Foto Selfie Kamera',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                  ),
                ),
                SizedBox(height: 10.h),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(sheetCtx, ImageSource.gallery),
                  icon: const Icon(
                    Icons.photo_library_outlined,
                    color: Colors.white70,
                  ),
                  label: const Text(
                    'Pilih Foto Wajah dari Galeri',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white24),
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                  ),
                ),
                SizedBox(height: 8.h),
                TextButton(
                  onPressed: () => Navigator.pop(sheetCtx),
                  child: const Text(
                    'Kembali ke Pemindaian Kamera',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (chosenSource == null || !mounted) {
      await _startLivenessDetection();
      return;
    }

    String? pickedPath;
    try {
      final picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: chosenSource,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 85,
      );

      if (file == null || !mounted) {
        await _startLivenessDetection();
        return;
      }
      pickedPath = file.path;

      final bool? confirmed = await _showSelfiePreviewDialog(pickedPath);
      if (confirmed != true || !mounted) {
        await _deleteTempFileSafe(pickedPath);
        await _startLivenessDetection();
        return;
      }

      setState(() => _isUploadingFace = true);
      await _submitToBackend(
        faceImagePath: pickedPath,
        faceData: [
          {
            'timestamp': DateTime.now().toIso8601String(),
            'status': 'manual_selfie_submitted',
            'liveness_mode': 'manual_selfie_fallback',
          },
        ],
      );
    } finally {
      await _deleteTempFileSafe(pickedPath);
    }
  }

  Future<bool?> _showSelfiePreviewDialog(String imagePath) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26.r)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),
                SizedBox(height: 16.h),
                Text(
                  'Pratinjau Foto Wajah',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 6.h),
                Text(
                  'Pastikan wajah terlihat terang, jelas, dan menghadap ke depan.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white60, fontSize: 12.sp),
                ),
                SizedBox(height: 16.h),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18.r),
                  child: SizedBox(
                    width: 220,
                    height: 270,
                    child: Image.file(File(imagePath), fit: BoxFit.cover),
                  ),
                ),
                SizedBox(height: 22.h),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetCtx, false),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.white24),
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.r),
                          ),
                        ),
                        child: const Text(
                          'Ganti Foto',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(sheetCtx, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          padding: EdgeInsets.symmetric(vertical: 14.h),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.r),
                          ),
                        ),
                        child: const Text(
                          'Kirim Verifikasi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitToBackend({
    required String faceImagePath,
    required List<Map<String, dynamic>> faceData,
  }) async {
    if (widget.kycId == null) {
      if (mounted) {
        setState(() => _isUploadingFace = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ID draf e-KTP tidak ditemukan. Silakan ulangi.'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    final response = await _kycService.submitFace(
      kycId: widget.kycId!,
      faceData: faceData,
      faceImagePath: faceImagePath,
      nik: widget.nik,
      name: widget.name,
      address: widget.address,
      rtRw: widget.rtRw,
      kecamatan: widget.kecamatan,
      desa: widget.desa,
    );

    if (!mounted) return;
    setState(() => _isUploadingFace = false);

    if (response['status'] != 'success') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            response['message'] ?? 'Gagal mengirim pengajuan verifikasi.',
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      await _startLivenessDetection();
      return;
    }

    // Status pengajuan setelah submit adalah 'pending' (menunggu peninjauan Admin Desa),
    // BUKAN langsung terverifikasi.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(VerificationGuard.prefsKey, false);
    await prefs.setString(VerificationGuard.statusPrefsKey, 'pending');

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AnimatedSuccessDialog(
        message:
            'Pengajuan Verifikasi Terkirim! Menunggu peninjauan Admin Desa.',
        isLogout: false,
      ),
    );

    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    Navigator.pop(context);
    Navigator.pop(context, true);
  }

  String _getCurrentInstructionTitle() {
    if (_isFaceInstructionSuccess) return 'Tahap Terverifikasi!';
    if (!_faceDetected) return 'Posisikan Wajah';

    switch (_livenessStep) {
      case 0:
        return 'Tatap Lurus ke Depan';
      case 1:
        return 'Tolehkan Kepala ke Samping';
      case 2:
        return 'Tolehkan ke Arah Sebaliknya';
      case 3:
        return 'Kedipkan Kedua Mata';
      case 4:
        return 'Tahan Wajah (Uji Cahaya Layar)';
      default:
        return 'Mengirim Data Verifikasi...';
    }
  }

  String _getCurrentInstructionSubtitle() {
    if (_isFaceInstructionSuccess) {
      return 'Bagus! Melanjutkan ke tahap berikutnya...';
    }
    if (!_faceDetected) {
      return 'Posisikan wajah Anda tepat di dalam bingkai oval';
    }

    switch (_livenessStep) {
      case 0:
        return 'Pastikan wajah berada di tengah lingkaran';
      case 1:
        return 'Tolehkan kepala perlahan ke kiri atau kanan';
      case 2:
        return 'Sekarang tolehkan kepala ke arah sebaliknya';
      case 3:
        return 'Kedipkan kedua mata Anda secara wajar';
      case 4:
        return 'Tetap menghadap layar hingga pengambilan selesai';
      default:
        return 'Mengamankan dan mengirim foto wajah ke server...';
    }
  }

  double _getLivenessProgressValue() {
    if (_livenessStep >= 5) return 1.0;
    double base = _livenessStep * 0.20;
    if (_isFaceInstructionSuccess) base += 0.20;
    return base.clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final double ovalWidth = size.width * 0.78;
    final double ovalHeight = ovalWidth * 1.12;

    return Scaffold(
      backgroundColor: const Color(0xFF030712),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_cameraError != null)
            Center(
              child: Padding(
                padding: EdgeInsets.all(24.0.w),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.videocam_off_rounded,
                      color: Colors.redAccent,
                      size: 42.sp,
                    ),
                    SizedBox(height: 12.h),
                    Text(
                      _cameraError!,
                      style: TextStyle(color: Colors.white70, fontSize: 13.5.sp),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 18.h),
                    ElevatedButton.icon(
                      onPressed: _openManualSelfieSheet,
                      icon: const Icon(
                        Icons.photo_camera_front_rounded,
                        color: Colors.white,
                      ),
                      label: const Text(
                        'Gunakan Foto Selfie',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (_isCameraInitialized && _cameraController != null)
            CameraPreview(_cameraController!)
          else
            const Center(
              child: CircularProgressIndicator(color: Color(0xFF2563EB)),
            ),
          if (_isCameraInitialized && _cameraController != null)
            CustomPaint(
              size: Size(size.width, size.height),
              painter: FaceScanMaskPainter(
                ovalWidth: ovalWidth,
                ovalHeight: ovalHeight,
                progress: _getLivenessProgressValue(),
                isSuccess: _isFaceInstructionSuccess,
                isFaceDetected: _faceDetected,
                laserProgress: _scannerAnimController.value,
                isTorchOn: _isTorchOn,
                screenFlashColor: _currentScreenFlashColor,
              ),
            ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.w,
                    vertical: 8.h,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: Container(
                          padding: EdgeInsets.all(8.w),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(120),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 16.sp,
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Flexible(
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 14.w,
                            vertical: 6.h,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(150),
                            borderRadius: BorderRadius.circular(20.r),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.shield_rounded,
                                color: const Color(0xFF10B981),
                                size: 16.sp,
                              ),
                              SizedBox(width: 6.w),
                              Flexible(
                                child: Text(
                                  'Verifikasi Wajah e-KYC',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: _isTorchOn
                            ? 'Matikan Senter'
                            : 'Nyalakan Senter Wajah',
                        icon: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: EdgeInsets.all(8.w),
                          decoration: BoxDecoration(
                            color: _isTorchOn
                                ? const Color(0xFFF59E0B)
                                : Colors.black.withAlpha(120),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _isTorchOn
                                  ? const Color(0xFFFDE68A)
                                  : Colors.white24,
                              width: 1.5,
                            ),
                            boxShadow: _isTorchOn
                                ? [
                                    BoxShadow(
                                      color: const Color(
                                        0xFFF59E0B,
                                      ).withAlpha(160),
                                      blurRadius: 10,
                                      spreadRadius: 2,
                                    ),
                                  ]
                                : [],
                          ),
                          child: Icon(
                            _isTorchOn
                                ? Icons.flash_on_rounded
                                : Icons.flash_off_rounded,
                            color: _isTorchOn ? Colors.white : Colors.white70,
                            size: 18.sp,
                          ),
                        ),
                        onPressed: _toggleTorch,
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 6.h),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16.w),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 5.w,
                      vertical: 4.h,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withAlpha(130),
                      borderRadius: BorderRadius.circular(14.r),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Row(
                      children: [
                        _buildStepPill('1. Posisi', 0),
                        SizedBox(width: 4.w),
                        _buildStepPill('2. Kanan', 1),
                        SizedBox(width: 4.w),
                        _buildStepPill('3. Kiri', 2),
                        SizedBox(width: 4.w),
                        _buildStepPill('4. Kedip', 3),
                        SizedBox(width: 4.w),
                        _buildStepPill('5. Cahaya', 4),
                      ],
                    ),
                  ),
                ),
                if (_brightnessWarning != null || _facePositionWarning != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 0),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 16.w,
                        vertical: 8.h,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (_brightnessWarning != null
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFFEF4444))
                                .withAlpha(220),
                        borderRadius: BorderRadius.circular(20.r),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(80),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _brightnessWarning != null
                                ? Icons.wb_sunny_rounded
                                : Icons.center_focus_strong_rounded,
                            color: Colors.white,
                            size: 16.sp,
                          ),
                          SizedBox(width: 8.w),
                          Flexible(
                            child: Text(
                              _brightnessWarning ?? _facePositionWarning!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.sp,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (_cameraError == null)
            Positioned(
              bottom: 24.h,
              left: 20.w,
              right: 20.w,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScaleTransition(
                    scale: _isFaceInstructionSuccess
                        ? _pulseAnimation
                        : const AlwaysStoppedAnimation(1.0),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 20.w,
                        vertical: 16.h,
                      ),
                      decoration: BoxDecoration(
                        color: _isFaceInstructionSuccess
                            ? const Color(0xFF064E3B).withAlpha(240)
                            : const Color(0xFF0F172A).withAlpha(235),
                        borderRadius: BorderRadius.circular(22.r),
                        border: Border.all(
                          color: _isFaceInstructionSuccess
                              ? const Color(0xFF10B981)
                              : const Color(0xFF2563EB).withAlpha(120),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color:
                                (_isFaceInstructionSuccess
                                        ? const Color(0xFF10B981)
                                        : const Color(0xFF2563EB))
                                    .withAlpha(70),
                            blurRadius: 20,
                            spreadRadius: 2,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          _LiveInstructionIcon(
                            livenessStep: _livenessStep,
                            isSuccess: _isFaceInstructionSuccess,
                            faceDetected: _faceDetected,
                            firstTurnSign: _firstTurnSign,
                          ),
                          SizedBox(width: 14.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _getCurrentInstructionTitle(),
                                  style: TextStyle(
                                    color: _isFaceInstructionSuccess
                                        ? const Color(0xFF6EE7B7)
                                        : Colors.white,
                                    fontSize: 15.5.sp,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                SizedBox(height: 2.h),
                                Text(
                                  _getCurrentInstructionSubtitle(),
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.w500,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 10.h),
                  TextButton.icon(
                    onPressed: _isUploadingFace ? null : _openManualSelfieSheet,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.black.withAlpha(140),
                      padding: EdgeInsets.symmetric(
                        horizontal: 14.w,
                        vertical: 6.h,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20.r),
                        side: const BorderSide(color: Colors.white24),
                      ),
                    ),
                    icon: Icon(
                      Icons.photo_camera_front_rounded,
                      color: Colors.white70,
                      size: 15.sp,
                    ),
                    label: Text(
                      'Kamera terkendala? Unggah Foto Selfie',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_isUploadingFace)
            Container(
              color: Colors.black.withAlpha(210),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24.w),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(
                        color: Color(0xFF10B981),
                        strokeWidth: 3.5,
                      ),
                      SizedBox(height: 20.h),
                      Text(
                        'Mengirim Pengajuan Verifikasi...',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        'Foto wajah dan data e-KTP sedang dienkripsi di server untuk peninjauan Admin Desa',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 12.5.sp,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStepPill(String label, int stepIndex) {
    final bool isPassed = _livenessStep > stepIndex;
    final bool isCurrent = _livenessStep == stepIndex;

    Color pillBg;
    Color textCol;
    Color borderCol;

    if (isPassed) {
      pillBg = const Color(0xFF10B981);
      textCol = Colors.white;
      borderCol = const Color(0xFF10B981);
    } else if (isCurrent) {
      pillBg = const Color(0xFF2563EB);
      textCol = Colors.white;
      borderCol = const Color(0xFF60A5FA);
    } else {
      pillBg = Colors.white.withAlpha(15);
      textCol = Colors.white54;
      borderCol = Colors.white10;
    }

    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: EdgeInsets.symmetric(vertical: 6.h),
        decoration: BoxDecoration(
          color: pillBg,
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(color: borderCol, width: isCurrent ? 1.5 : 1),
          boxShadow: isCurrent
              ? [
                  BoxShadow(
                    color: const Color(0xFF2563EB).withAlpha(90),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [],
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: textCol,
            fontSize: 10.sp,
            fontWeight: isCurrent || isPassed
                ? FontWeight.bold
                : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _LiveInstructionIcon extends StatefulWidget {
  final int livenessStep;
  final bool isSuccess;
  final bool faceDetected;
  final int? firstTurnSign;

  const _LiveInstructionIcon({
    required this.livenessStep,
    required this.isSuccess,
    required this.faceDetected,
    this.firstTurnSign,
  });

  @override
  State<_LiveInstructionIcon> createState() => _LiveInstructionIconState();
}

class _LiveInstructionIconState extends State<_LiveInstructionIcon>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _turnController;
  late AnimationController _blinkController;
  late AnimationController _successController;

  late Animation<double> _pulseAnimation;
  late Animation<double> _turnAnimation;
  late Animation<double> _blinkScaleAnimation;
  late Animation<double> _successScaleAnimation;

  @override
  void initState() {
    super.initState();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.90, end: 1.10).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOutSine),
    );

    _turnController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _turnAnimation = Tween<double>(begin: -1.0, end: 1.0).animate(
      CurvedAnimation(parent: _turnController, curve: Curves.easeInOutCubic),
    );

    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _blinkScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween<double>(1.0), weight: 65),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 0.05,
        ).chain(CurveTween(curve: Curves.easeInQuad)),
        weight: 8,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(0.05), weight: 6),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.05,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutQuad)),
        weight: 9,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(1.0), weight: 12),
    ]).animate(_blinkController);

    _successController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _successScaleAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _successController, curve: Curves.elasticOut),
    );

    if (widget.isSuccess) {
      _successController.forward(from: 0.0);
    }
  }

  @override
  void didUpdateWidget(covariant _LiveInstructionIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isSuccess && widget.isSuccess) {
      _successController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _turnController.dispose();
    _blinkController.dispose();
    _successController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isSuccess = widget.isSuccess;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 52.w,
      height: 52.w,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isSuccess
              ? const [Color(0xFF10B981), Color(0xFF059669)]
              : const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
        ),
        boxShadow: [
          BoxShadow(
            color:
                (isSuccess ? const Color(0xFF10B981) : const Color(0xFF3B82F6))
                    .withAlpha(isSuccess ? 140 : 100),
            blurRadius: isSuccess ? 16 : 10,
            spreadRadius: isSuccess ? 3 : 1,
          ),
        ],
      ),
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(scale: animation, child: child),
          ),
          child: _buildAnimatedContent(
            key: ValueKey('${widget.livenessStep}_$isSuccess'),
          ),
        ),
      ),
    );
  }

  Widget _buildAnimatedContent({required Key key}) {
    if (widget.isSuccess) {
      return ScaleTransition(
        key: key,
        scale: _successScaleAnimation,
        child: Icon(Icons.check_rounded, color: Colors.white, size: 30.sp),
      );
    }

    switch (widget.livenessStep) {
      case 0:
        return AnimatedBuilder(
          key: key,
          animation: _pulseAnimation,
          builder: (context, child) {
            return Stack(
              alignment: Alignment.center,
              children: [
                Transform.scale(
                  scale: _pulseAnimation.value,
                  child: Icon(
                    Icons.center_focus_strong_rounded,
                    color: Colors.white.withAlpha(150),
                    size: 29.sp,
                  ),
                ),
                Icon(Icons.face_rounded, color: Colors.white, size: 19.sp),
              ],
            );
          },
        );

      case 1:
        return AnimatedBuilder(
          key: key,
          animation: _turnAnimation,
          builder: (context, child) {
            final double slideX = _turnAnimation.value * 3.w;
            final double tiltAngle = _turnAnimation.value * 0.10;
            return Transform.translate(
              offset: Offset(slideX, 0),
              child: Transform.rotate(
                angle: tiltAngle,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.face_rounded, color: Colors.white, size: 20.sp),
                    SizedBox(width: 2.w),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 16.sp,
                    ),
                  ],
                ),
              ),
            );
          },
        );

      case 2:
        final bool turnLeft = widget.firstTurnSign != -1;
        return AnimatedBuilder(
          key: key,
          animation: _turnAnimation,
          builder: (context, child) {
            final double direction = turnLeft ? -1.0 : 1.0;
            final double slideX = (_turnAnimation.value * 3.w) * direction;
            final double tiltAngle = (_turnAnimation.value * 0.10) * direction;
            return Transform.translate(
              offset: Offset(slideX, 0),
              child: Transform.rotate(
                angle: tiltAngle,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: turnLeft
                      ? [
                          Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                            size: 16.sp,
                          ),
                          SizedBox(width: 2.w),
                          Icon(
                            Icons.face_rounded,
                            color: Colors.white,
                            size: 20.sp,
                          ),
                        ]
                      : [
                          Icon(
                            Icons.face_rounded,
                            color: Colors.white,
                            size: 20.sp,
                          ),
                          SizedBox(width: 2.w),
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 16.sp,
                          ),
                        ],
                ),
              ),
            );
          },
        );

      case 3:
        return AnimatedBuilder(
          key: key,
          animation: _blinkScaleAnimation,
          builder: (context, child) {
            final double scaleY = _blinkScaleAnimation.value;
            final bool isShut = scaleY <= 0.22;
            return isShut
                ? Icon(Icons.remove_rounded, color: Colors.white, size: 28.sp)
                : Transform.scale(
                    scaleY: scaleY,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.remove_red_eye_rounded,
                      color: Colors.white,
                      size: 26.sp,
                    ),
                  );
          },
        );

      case 4:
        return AnimatedBuilder(
          key: key,
          animation: _pulseAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: _pulseAnimation.value,
              child: Icon(
                Icons.flare_rounded,
                color: Colors.white,
                size: 26.sp,
              ),
            );
          },
        );

      default:
        return Icon(
          Icons.verified_user_rounded,
          key: key,
          color: Colors.white,
          size: 26.sp,
        );
    }
  }
}

class FaceScanMaskPainter extends CustomPainter {
  final double ovalWidth;
  final double ovalHeight;
  final double progress;
  final bool isSuccess;
  final bool isFaceDetected;
  final double laserProgress;
  final bool isTorchOn;
  final Color? screenFlashColor;

  FaceScanMaskPainter({
    required this.ovalWidth,
    required this.ovalHeight,
    required this.progress,
    required this.isSuccess,
    required this.isFaceDetected,
    required this.laserProgress,
    this.isTorchOn = false,
    this.screenFlashColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final Rect fullScreenRect = Offset.zero & size;
    final Offset center = Offset(size.width / 2, size.height * 0.44);

    final Rect ovalRect = Rect.fromCenter(
      center: center,
      width: ovalWidth,
      height: ovalHeight,
    );

    final Path backgroundPath = Path()..addRect(fullScreenRect);
    final Path ovalPath = Path()..addOval(ovalRect);
    final Path maskPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      ovalPath,
    );

    final Color activeMaskColor = screenFlashColor != null
        ? screenFlashColor!.withAlpha(235)
        : (isTorchOn ? const Color(0xFFFFFFFF) : const Color(0xE0050B14));

    final Paint maskPaint = Paint()..color = activeMaskColor;
    canvas.drawPath(maskPath, maskPaint);

    if (screenFlashColor != null || isTorchOn) {
      final Color haloColor = screenFlashColor ?? const Color(0xFFFFFBEB);
      final Paint torchHaloPaint = Paint()
        ..color = haloColor.withAlpha(225)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16.0
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
      canvas.drawOval(ovalRect, torchHaloPaint);
    }

    final Paint trackBorderPaint = Paint()
      ..color = isTorchOn
          ? const Color(0xFFCBD5E1)
          : Colors.white.withAlpha(40)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawOval(ovalRect, trackBorderPaint);

    final Color progressColor = isSuccess
        ? const Color(0xFF10B981)
        : (isFaceDetected ? const Color(0xFF2563EB) : const Color(0xFFEF4444));

    final Paint glowPaint = Paint()
      ..color = progressColor.withAlpha(isSuccess ? 120 : 70)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawOval(ovalRect, glowPaint);

    if (progress > 0) {
      final Paint progressPaint = Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: 3 * math.pi / 2,
          colors: isSuccess
              ? [const Color(0xFF34D399), const Color(0xFF10B981)]
              : [
                  const Color(0xFF60A5FA),
                  const Color(0xFF2FA2F1),
                  const Color(0xFF0284C7),
                ],
        ).createShader(ovalRect)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 5.5;

      final double sweepAngle = 2 * math.pi * progress;
      canvas.drawArc(ovalRect, -math.pi / 2, sweepAngle, false, progressPaint);
    }

    _drawBiometricCornerBrackets(
      canvas,
      center,
      ovalWidth,
      ovalHeight,
      progressColor,
    );

    if (isFaceDetected && !isSuccess) {
      final double laserY =
          (center.dy - ovalHeight / 2) + (ovalHeight * laserProgress);
      final double halfWidthAtY =
          (ovalWidth / 2) *
          math.sqrt(
            (1 - math.pow((laserY - center.dy) / (ovalHeight / 2), 2)).clamp(
              0.0,
              1.0,
            ),
          );

      final Paint laserPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.transparent,
            const Color(0xFF60A5FA).withAlpha(180),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromLTWH(center.dx - halfWidthAtY, laserY - 1, halfWidthAtY * 2, 2),
        )
        ..strokeWidth = 2.0;

      canvas.drawLine(
        Offset(center.dx - halfWidthAtY + 10, laserY),
        Offset(center.dx + halfWidthAtY - 10, laserY),
        laserPaint,
      );
    }
  }

  void _drawBiometricCornerBrackets(
    Canvas canvas,
    Offset center,
    double width,
    double height,
    Color color,
  ) {
    final Paint bracketPaint = Paint()
      ..color = color.withAlpha(220)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;

    const double bracketLen = 18.0;
    final double left = center.dx - width / 2 - 6;
    final double right = center.dx + width / 2 + 6;
    final double top = center.dy - height / 2 - 6;
    final double bottom = center.dy + height / 2 + 6;

    canvas.drawLine(
      Offset(left, top + bracketLen),
      Offset(left, top),
      bracketPaint,
    );
    canvas.drawLine(
      Offset(left, top),
      Offset(left + bracketLen, top),
      bracketPaint,
    );

    canvas.drawLine(
      Offset(right - bracketLen, top),
      Offset(right, top),
      bracketPaint,
    );
    canvas.drawLine(
      Offset(right, top),
      Offset(right, top + bracketLen),
      bracketPaint,
    );

    canvas.drawLine(
      Offset(left, bottom - bracketLen),
      Offset(left, bottom),
      bracketPaint,
    );
    canvas.drawLine(
      Offset(left, bottom),
      Offset(left + bracketLen, bottom),
      bracketPaint,
    );

    canvas.drawLine(
      Offset(right - bracketLen, bottom),
      Offset(right, bottom),
      bracketPaint,
    );
    canvas.drawLine(
      Offset(right, bottom),
      Offset(right, bottom - bracketLen),
      bracketPaint,
    );
  }

  @override
  bool shouldRepaint(covariant FaceScanMaskPainter oldDelegate) {
    return oldDelegate.ovalWidth != ovalWidth ||
        oldDelegate.ovalHeight != ovalHeight ||
        oldDelegate.progress != progress ||
        oldDelegate.isSuccess != isSuccess ||
        oldDelegate.isFaceDetected != isFaceDetected ||
        oldDelegate.laserProgress != laserProgress ||
        oldDelegate.isTorchOn != isTorchOn ||
        oldDelegate.screenFlashColor != screenFlashColor;
  }
}
