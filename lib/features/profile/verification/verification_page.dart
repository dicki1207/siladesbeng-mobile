import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:siladesbeng_mobile/features/profile/verification/camera_recording_page.dart';
import 'package:siladesbeng_mobile/features/profile/verification/ktp_camera_scanner_page.dart';
import 'package:siladesbeng_mobile/services/kemitraan_service.dart';
import 'package:siladesbeng_mobile/services/kyc_service.dart';

class VerificationPage extends StatefulWidget {
  const VerificationPage({super.key});

  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  static const String _lockedKecamatanName = 'Kecamatan Bengkalis';

  final _nameController = TextEditingController();
  final _nikController = TextEditingController();
  final _addressController = TextEditingController();
  final _rtRwController = TextEditingController();

  String _kecamatanLabel = _lockedKecamatanName;
  String? _selectedDesa;
  List<dynamic> _desas = [];

  bool _isLoadingRegions = true;
  final KemitraanService _kemitraanService = KemitraanService();
  final KycService _kycService = KycService();

  bool _hasUploadedKtp = false;
  bool _isProcessingOcr = false;
  int? _kycId;
  String? _ktpPath;

  @override
  void initState() {
    super.initState();
    _fetchRegions();
  }

  @override
  void dispose() {
    _cleanupTempFile(_ktpPath);
    _nameController.dispose();
    _nikController.dispose();
    _addressController.dispose();
    _rtRwController.dispose();
    super.dispose();
  }

  Future<void> _cleanupTempFile(String? path) async {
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

  Future<void> _fetchRegions() async {
    final regions = await _kemitraanService.getRegions();
    if (!mounted) return;

    Map<String, dynamic>? bengkalisKec;
    for (final item in regions) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] ?? '').toString().toLowerCase();
        if (name.contains('bengkalis')) {
          bengkalisKec = item;
          break;
        }
      }
    }
    bengkalisKec ??= regions.isNotEmpty && regions.first is Map<String, dynamic>
        ? regions.first as Map<String, dynamic>
        : null;

    setState(() {
      if (bengkalisKec != null) {
        _kecamatanLabel =
            bengkalisKec['name']?.toString() ?? _lockedKecamatanName;
        _desas = (bengkalisKec['children'] as List<dynamic>?) ?? [];
      }
      _isLoadingRegions = false;
    });
  }

  String _normalizeVillageName(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'^(desa|kelurahan|kel\.?)\s+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String? _matchOcrDesaToDropdown(String? rawOcrDesa) {
    if (rawOcrDesa == null || rawOcrDesa.trim().isEmpty || _desas.isEmpty) {
      return null;
    }
    final target = _normalizeVillageName(rawOcrDesa);
    if (target.isEmpty) return null;

    for (final d in _desas) {
      final candidate = d['name']?.toString() ?? '';
      final normCandidate = _normalizeVillageName(candidate);
      if (normCandidate == target ||
          normCandidate.contains(target) ||
          target.contains(normCandidate)) {
        return candidate;
      }
    }
    return null;
  }

  Future<void> _scanKtp() async {
    final String? imagePath = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const KtpCameraScannerPage()),
    );

    if (imagePath != null && mounted) {
      await _processKtpImage(imagePath);
    }
  }

  Future<void> _pickKtpFromGallery() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
    if (image != null && mounted) {
      await _processKtpImage(image.path);
    }
  }

  Future<void> _resetKtpUpload() async {
    final prevPath = _ktpPath;
    setState(() {
      _hasUploadedKtp = false;
      _kycId = null;
      _ktpPath = null;
    });
    await _cleanupTempFile(prevPath);
  }

  Future<void> _processKtpImage(String path) async {
    final oldPath = _ktpPath;
    if (oldPath != null && oldPath != path) {
      await _cleanupTempFile(oldPath);
    }

    setState(() {
      _isProcessingOcr = true;
      _ktpPath = path;
    });

    final response = await _kycService.processKtp(imagePath: path);

    if (!mounted) return;

    setState(() {
      _isProcessingOcr = false;
    });

    if (response['status'] == 'success') {
      _kycId = response['kyc_id'] is int
          ? response['kyc_id'] as int
          : int.tryParse(response['kyc_id']?.toString() ?? '');
      final ocrData = response['ocr_data'] is Map
          ? Map<String, dynamic>.from(response['ocr_data'] as Map)
          : <String, dynamic>{};

      setState(() {
        _hasUploadedKtp = true;
        if (ocrData['name'] != null &&
            ocrData['name'].toString().trim().isNotEmpty) {
          _nameController.text = ocrData['name'].toString().trim();
        }
        if (ocrData['nik'] != null) {
          final digitsOnly = ocrData['nik'].toString().replaceAll(
            RegExp(r'\D'),
            '',
          );
          if (digitsOnly.isNotEmpty) {
            _nikController.text = digitsOnly;
          }
        }
        if (ocrData['address'] != null &&
            ocrData['address'].toString().trim().isNotEmpty) {
          _addressController.text = ocrData['address'].toString().trim();
        }

        final rtVal = ocrData['rt']?.toString().trim() ?? '';
        final rwVal = ocrData['rw']?.toString().trim() ?? '';
        if (rtVal.isNotEmpty || rwVal.isNotEmpty) {
          _rtRwController.text = rwVal.isNotEmpty ? '$rtVal/$rwVal' : rtVal;
        }

        final matchedDesa = _matchOcrDesaToDropdown(
          ocrData['desa']?.toString(),
        );
        if (matchedDesa != null) {
          _selectedDesa = matchedDesa;
        }
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('e-KTP berhasil dipindai & data terbaca otomatis.'),
          backgroundColor: Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      await _cleanupTempFile(path);
      if (!mounted) return;
      setState(() => _ktpPath = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(response['message'] ?? 'Gagal membaca e-KTP.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _proceedToCamera() {
    final cleanNik = _nikController.text.replaceAll(RegExp(r'\s+'), '');
    final cleanName = _nameController.text.trim();
    final cleanAddress = _addressController.text.trim();

    if (_kycId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pindai atau unggah foto e-KTP terlebih dahulu.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (cleanName.isEmpty || cleanAddress.isEmpty || _selectedDesa == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Harap lengkapi Nama, Desa/Kelurahan, dan Alamat sesuai e-KTP.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (!RegExp(r'^\d{16}$').hasMatch(cleanNik)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('NIK harus terdiri dari tepat 16 digit angka.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CameraRecordingPage(
          kycId: _kycId,
          nik: cleanNik,
          name: cleanName,
          address: cleanAddress,
          rtRw: _rtRwController.text.trim(),
          kecamatan: _kecamatanLabel,
          desa: _selectedDesa,
        ),
      ),
    ).then((isSubmitted) async {
      if (!mounted) return;
      if (isSubmitted == true) {
        final pathToClean = _ktpPath;
        _ktpPath = null;
        await _cleanupTempFile(pathToClean);
        if (mounted) {
          Navigator.pop(context, true);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Verifikasi Identitas (e-KYC)',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16.5.sp,
            letterSpacing: 0.2,
          ),
        ),
        backgroundColor: const Color(0xFF2563EB),
        iconTheme: const IconThemeData(color: Colors.white),
        centerTitle: true,
        elevation: 0,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [const Color(0xFF0F172A), const Color(0xFF1E293B)]
                  : [const Color(0xFF2FA2F1), const Color(0xFF0284C7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: ClipRRect(
            child: Stack(
              children: [
                Positioned(
                  top: -30,
                  right: -20,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withAlpha(22),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -20,
                  left: -15,
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withAlpha(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: _isLoadingRegions
          ? const Center(child: CircularProgressIndicator())
          : _isProcessingOcr
          ? _buildLoadingState()
          : !_hasUploadedKtp
          ? _buildUploadState()
          : _buildFormState(),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_ktpPath != null && File(_ktpPath!).existsSync()) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16.r),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFF2563EB),
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(16.r),
                  ),
                  child: Image.file(
                    File(_ktpPath!),
                    width: 220,
                    height: 140,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              SizedBox(height: 24.h),
            ],
            const CircularProgressIndicator(color: Color(0xFF2563EB)),
            SizedBox(height: 18.h),
            Text(
              'Membaca Data e-KTP (OCR)...',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 4.h),
            Text(
              'Mengekstrak NIK, Nama, dan Alamat serta mengenkripsi berkas di server',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.sp, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadState() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const primaryColor = Color(0xFF0EA5E9);

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: 20.0.w, vertical: 16.0.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                    : [const Color(0xFFF0F9FF), const Color(0xFFE0F2FE)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFBAE6FD),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: EdgeInsets.all(10.w),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.document_scanner_rounded,
                    color: primaryColor,
                    size: 24.sp,
                  ),
                ),
                SizedBox(width: 14.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Langkah 1: Pindai e-KTP Asli',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5.sp,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        'Posisikan e-KTP di dalam bingkai kamera untuk ekstraksi data otomatis.',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF64748B),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 20.h),
          GestureDetector(
            onTap: _scanKtp,
            child: AspectRatio(
              aspectRatio: 1.58,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(20.r),
                  border: Border.all(
                    color: primaryColor.withValues(alpha: isDark ? 0.6 : 0.8),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withValues(
                        alpha: isDark ? 0.15 : 0.08,
                      ),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned(
                      top: 14.h,
                      left: 14.w,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: primaryColor, width: 3),
                            left: BorderSide(color: primaryColor, width: 3),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 14.h,
                      right: 14.w,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: primaryColor, width: 3),
                            right: BorderSide(color: primaryColor, width: 3),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 14.h,
                      left: 14.w,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: primaryColor, width: 3),
                            left: BorderSide(color: primaryColor, width: 3),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 14.h,
                      right: 14.w,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: primaryColor, width: 3),
                            right: BorderSide(color: primaryColor, width: 3),
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16.w),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: EdgeInsets.all(14.w),
                              decoration: BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.camera_enhance_rounded,
                                color: primaryColor,
                                size: 34.sp,
                              ),
                            ),
                            SizedBox(height: 10.h),
                            Text(
                              'Ketuk untuk Membuka Kamera',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13.5.sp,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                            SizedBox(height: 4.h),
                            Text(
                              'Mendukung pembacaan NIK & Nama otomatis',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                color: isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: 20.h),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _scanKtp,
              icon: Icon(Icons.camera_alt_rounded, size: 18.sp),
              label: Text(
                'Buka Pemindai e-KTP',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.sp),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
                elevation: 0,
              ),
            ),
          ),
          SizedBox(height: 10.h),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: _pickKtpFromGallery,
              icon: Icon(
                Icons.photo_library_outlined,
                size: 18.sp,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
              label: Text(
                'Unggah Foto KTP dari Galeri',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5.sp,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
              ),
            ),
          ),
          SizedBox(height: 20.h),
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.lightbulb_outline_rounded,
                      color: Colors.amber[700],
                      size: 18.sp,
                    ),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Text(
                        'Panduan Pemindaian e-KTP:',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.sp,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 10.h),
                _buildTipRow('Gunakan e-KTP fisik asli (maksimal ukuran 5 MB).'),
                SizedBox(height: 6.h),
                _buildTipRow(
                  'Pastikan seluruh bagian KTP masuk ke dalam bingkai.',
                ),
                SizedBox(height: 6.h),
                _buildTipRow(
                  'Pastikan tulisan NIK & Nama jelas serta tidak tertutup kilau lampu.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTipRow(String tip) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.check_circle_outline_rounded,
          size: 15.sp,
          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            tip,
            style: TextStyle(
              fontSize: 12.sp,
              color: isDark ? Colors.white70 : const Color(0xFF64748B),
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFormState() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: EdgeInsets.all(20.0.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: EdgeInsets.all(14.w),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withAlpha(20),
              borderRadius: BorderRadius.circular(15.r),
              border: Border.all(color: const Color(0xFF10B981).withAlpha(60)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: const Color(0xFF10B981),
                  size: 32.sp,
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Konfirmasi Data e-KTP',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.sp,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        'Periksa dan perbaiki jika ada teks hasil pemindaian yang belum tepat sebelum lanjut verifikasi wajah.',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF475569),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_ktpPath != null && File(_ktpPath!).existsSync()) ...[
            SizedBox(height: 16.h),
            ClipRRect(
              borderRadius: BorderRadius.circular(14.r),
              child: AspectRatio(
                aspectRatio: 1.58,
                child: Image.file(File(_ktpPath!), fit: BoxFit.cover),
              ),
            ),
          ],
          SizedBox(height: 10.h),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _resetKtpUpload,
              icon: Icon(Icons.refresh_rounded, size: 16.sp),
              label: Text(
                'Unggah Ulang e-KTP',
                style: TextStyle(fontSize: 12.5.sp, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          SizedBox(height: 8.h),
          _buildTextField(
            controller: _nameController,
            labelText: 'Nama Lengkap (Sesuai e-KTP)',
            icon: Icons.person_outline_rounded,
          ),
          _buildTextField(
            controller: _nikController,
            labelText: 'NIK e-KTP (16 Digit)',
            icon: Icons.badge_outlined,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(16),
            ],
          ),
          // Kecamatan Terkunci (Kecamatan Bengkalis)
          Padding(
            padding: EdgeInsets.only(bottom: 16.h),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 15.h),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E293B).withAlpha(180)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(15.r),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.map_outlined,
                    size: 20.sp,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Text(
                      _kecamatanLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF334155),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 16.sp,
                    color: Colors.grey,
                  ),
                ],
              ),
            ),
          ),
          // Desa / Kelurahan Dropdown (31 Desa/Kelurahan Kecamatan Bengkalis)
          Padding(
            padding: EdgeInsets.only(bottom: 16.h),
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _selectedDesa,
              icon: const Icon(Icons.arrow_drop_down, color: Colors.grey),
              decoration: InputDecoration(
                hintText: 'Pilih Desa / Kelurahan Domisili',
                hintStyle: const TextStyle(color: Colors.grey),
                prefixIcon: Icon(
                  Icons.location_city_outlined,
                  color: Theme.of(context).iconTheme.color,
                ),
                filled: true,
                fillColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15.r),
                  borderSide: BorderSide(
                    color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15.r),
                  borderSide: BorderSide(
                    color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                  ),
                ),
              ),
              items: _desas.map((desa) {
                final nameStr = desa['name'].toString();
                return DropdownMenuItem<String>(
                  value: nameStr,
                  child: Text(
                    nameStr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: _desas.isEmpty
                  ? null
                  : (val) {
                      setState(() {
                        _selectedDesa = val;
                      });
                    },
            ),
          ),
          _buildTextField(
            controller: _rtRwController,
            labelText: 'RT / RW (Contoh: 001/002)',
            icon: Icons.pin_drop_outlined,
          ),
          _buildTextField(
            controller: _addressController,
            labelText: 'Alamat Lengkap (Jalan, No. Rumah)',
            icon: Icons.home_outlined,
          ),
          SizedBox(height: 16.h),
          SizedBox(
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _proceedToCamera,
              icon: const Icon(Icons.face_rounded),
              label: const Text(
                'Data Sesuai, Lanjut Verifikasi Wajah',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15.r),
                ),
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
              ),
            ),
          ),
          SizedBox(height: 20.h),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String labelText,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
    List<TextInputFormatter>? inputFormatters,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        style: TextStyle(color: Theme.of(context).textTheme.bodyLarge?.color),
        decoration: InputDecoration(
          labelText: labelText,
          labelStyle: const TextStyle(color: Colors.grey),
          prefixIcon: Icon(icon, color: Theme.of(context).iconTheme.color),
          filled: true,
          fillColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15.r),
            borderSide: BorderSide(
              color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15.r),
            borderSide: BorderSide(
              color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
            ),
          ),
          contentPadding: EdgeInsets.symmetric(
            vertical: 16.h,
            horizontal: 20.w,
          ),
        ),
      ),
    );
  }
}
