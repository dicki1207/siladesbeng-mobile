import 'dart:convert';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/api_config.dart';
import 'package:siladesbeng_mobile/features/transaction/transaction_receipt_page.dart';
import 'package:siladesbeng_mobile/services/rental_service.dart';

class TransactionDetailPage extends StatefulWidget {
  final Map<String, dynamic> transaction;

  const TransactionDetailPage({super.key, required this.transaction});

  @override
  State<TransactionDetailPage> createState() => _TransactionDetailPageState();
}

class _TransactionDetailPageState extends State<TransactionDetailPage> {
  late Map<String, dynamic> _tx;
  bool _isUploadingProof = false;
  bool _isLoadingReceipt = false;
  bool _isCancellingOrder = false;
  File? _localUploadedProofFile;

  @override
  void initState() {
    super.initState();
    _tx = Map<String, dynamic>.from(widget.transaction);
  }

  bool get _isGasOrder {
    final cat = (_tx['category']?.toString() ?? '').toLowerCase();
    return cat.contains('gas');
  }

  bool get _isRentalOrFacilityOrder {
    final cat = (_tx['category']?.toString() ?? '').toLowerCase();
    return cat.contains('penyewaan') ||
        cat.contains('kendaraan') ||
        cat.contains('fasilitas');
  }

  bool get _canCancelOrder {
    if (!_isRentalOrFacilityOrder) return false;
    final raw = _tx['raw_data'] is Map ? (_tx['raw_data'] as Map) : const {};
    final String rawStatus = (raw['status']?.toString() ?? '').toLowerCase();
    final String uiStatus = (_tx['status']?.toString() ?? '').toLowerCase();
    return rawStatus == 'pending' ||
        (rawStatus.isEmpty && uiStatus.contains('menunggu'));
  }

  Future<void> _confirmAndCancelOrder() async {
    if (_isCancellingOrder || !_canCancelOrder) return;

    final raw = _tx['raw_data'] is Map
        ? Map<String, dynamic>.from(_tx['raw_data'] as Map)
        : <String, dynamic>{};
    final int? orderId = int.tryParse(
      (raw['id'] ?? _tx['id'])?.toString() ?? '',
    );
    if (orderId == null) return;

    final reasonCtrl = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.r),
        ),
        title: Text(
          'Batalkan Pesanan?',
          style: TextStyle(
            fontSize: 16.sp,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pesanan yang masih berstatus Menunggu dapat dibatalkan langsung tanpa mengurangi kuota persediaan.',
              style: TextStyle(
                fontSize: 12.5.sp,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
                height: 1.4,
              ),
            ),
            SizedBox(height: 12.h),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              style: TextStyle(fontSize: 13.sp),
              decoration: InputDecoration(
                hintText: 'Alasan pembatalan (opsional)',
                hintStyle: TextStyle(fontSize: 12.sp),
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12.r),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Kembali'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );

    final String reason = reasonCtrl.text.trim().isEmpty
        ? 'Dibatalkan oleh pengguna'
        : reasonCtrl.text.trim();
    reasonCtrl.dispose();

    if (confirmed != true || !mounted) return;

    setState(() => _isCancellingOrder = true);
    final rentalService = RentalService();
    final String cat = (_tx['category']?.toString() ?? '').toLowerCase();

    Map<String, dynamic> res;
    if (cat.contains('kendaraan')) {
      res = await rentalService.cancelMobilBooking(orderId, reason: reason);
    } else if (cat.contains('fasilitas')) {
      res = await rentalService.cancelFasilitasBooking(orderId, reason: reason);
    } else {
      res = await rentalService.cancelRentalBooking(orderId, reason: reason);
    }

    if (!mounted) return;
    setState(() => _isCancellingOrder = false);

    if (res['status'] == 'success') {
      setState(() {
        _tx['status'] = 'Batal';
        raw['status'] = 'cancelled';
        raw['cancellation_reason'] = reason;
        _tx['raw_data'] = raw;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Pesanan berhasil dibatalkan.',
          ),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Gagal membatalkan pesanan.',
          ),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _normalizeStorageUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path
          .replaceAll('http://localhost:8000', ApiConfig.baseUrl)
          .replaceAll('http://127.0.0.1:8000', ApiConfig.baseUrl);
    }
    final clean = path.startsWith('/') ? path.substring(1) : path;
    if (clean.startsWith('storage/')) {
      return '${ApiConfig.baseUrl}/$clean';
    }
    return '${ApiConfig.baseUrl}/storage/$clean';
  }

  Future<void> _pickAndUploadGasPaymentProof() async {
    if (_isUploadingProof) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          20.w,
          16.h,
          20.w,
          MediaQuery.of(ctx).viewInsets.bottom + 24.h,
        ),
        decoration: BoxDecoration(
          color: Theme.of(ctx).scaffoldBackgroundColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Unggah Bukti Pembayaran Gas',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              SizedBox(height: 6.h),
              Text(
                'Pilih foto struk transfer atau bukti pembayaran e-wallet (JPG/PNG maks. 5 MB).',
                style: TextStyle(
                  fontSize: 12.sp,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
              SizedBox(height: 16.h),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: Color(0xFF2563EB),
                ),
                title: Text(
                  'Pilih dari Galeri Foto',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.sp,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14.r),
                ),
                leading: const Icon(
                  Icons.camera_alt_rounded,
                  color: Color(0xFF0284C7),
                ),
                title: Text(
                  'Ambil Foto Struk Transfer',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.sp,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) return;

    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1600,
      );
      if (picked == null) return;

      final file = File(picked.path);
      final sizeBytes = await file.length();
      if (sizeBytes > 5 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ukuran file bukti pembayaran maksimal 5 MB.'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      final raw = _tx['raw_data'] is Map
          ? Map<String, dynamic>.from(_tx['raw_data'] as Map)
          : <String, dynamic>{};
      final orderId = raw['id'] ?? _tx['id'];
      if (orderId == null) return;

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      if (token == null) return;

      if (!mounted) return;
      setState(() => _isUploadingProof = true);

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiConfig.baseUrl}/api/gas/payment/$orderId'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.headers['Accept'] = 'application/json';
      request.files.add(
        await http.MultipartFile.fromPath('payment_proof', file.path),
      );

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      final data = json.decode(response.body);

      if (!mounted) return;
      setState(() => _isUploadingProof = false);

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          data['success'] == true) {
        setState(() {
          _localUploadedProofFile = file;
          raw['proof_of_payment'] = 'uploaded_local';
          _tx['raw_data'] = raw;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ??
                  'Bukti pembayaran dikirim. Petugas akan memeriksanya.',
            ),
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['message']?.toString() ??
                  'Gagal mengunggah bukti pembayaran.',
            ),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploadingProof = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Terjadi kesalahan koneksi saat mengunggah bukti.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showProofPreviewDialog(String? remoteProofPath) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.all(20.w),
        child: Container(
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            color: Theme.of(ctx).cardColor,
            borderRadius: BorderRadius.circular(20.r),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Bukti Pembayaran Transfer',
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              SizedBox(height: 8.h),
              ClipRRect(
                borderRadius: BorderRadius.circular(14.r),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: 420.h),
                  child: _localUploadedProofFile != null
                      ? Image.file(
                          _localUploadedProofFile!,
                          fit: BoxFit.contain,
                        )
                      : CachedNetworkImage(
                          imageUrl: _normalizeStorageUrl(remoteProofPath ?? ''),
                          fit: BoxFit.contain,
                          placeholder: (_, _) => SizedBox(
                            height: 180.h,
                            child: const Center(
                              child: CircularProgressIndicator(),
                            ),
                          ),
                          errorWidget: (_, _, _) => SizedBox(
                            height: 140.h,
                            child: const Center(
                              child: Icon(
                                Icons.broken_image_rounded,
                                size: 40,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    final s = status.toLowerCase();
    if (s.contains('selesai') || s.contains('completed')) {
      return const Color(0xFF10B981); // Emerald Green
    } else if (s.contains('batal') ||
        s.contains('cancel') ||
        s.contains('reject')) {
      return const Color(0xFFEF4444); // Red
    } else if (s.contains('dikonfirmasi') ||
        s.contains('diproses') ||
        s.contains('dikirim') ||
        s.contains('ready') ||
        s.contains('processing')) {
      return const Color(0xFF0EA5E9); // Sky Blue
    } else {
      return const Color(0xFFF59E0B); // Amber / Orange
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = _getStatusColor(_tx['status']?.toString() ?? '');
    final raw = _tx['raw_data'] is Map<String, dynamic> ? _tx['raw_data'] : {};

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: const Color(0xFF2563EB),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 20.sp,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Detail Aktivitas',
          style: TextStyle(
            color: Colors.white,
            fontSize: 17.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.3,
          ),
        ),
        centerTitle: true,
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
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                children: [
                  _buildStatusHeader(isDark, statusColor, raw),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 16.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_isGasOrder || _isRentalOrFacilityOrder)
                          _buildGasPaymentProofCard(isDark, raw),
                        _buildGeneralDetails(isDark),
                        _buildCatatanCard(isDark),
                        SizedBox(height: 20.h),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildStickyBottomBar(isDark),
        ],
      ),
    );
  }

  Widget _buildStatusHeader(bool isDark, Color statusColor, Map raw) {
    final orderNumber = raw['order_number']?.toString() ??
        (_tx['id'] != null ? '#TRX-${_tx['id']}' : '');

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 20.h),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28.r),
          bottomRight: Radius.circular(28.r),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 50 : 10),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (orderNumber.isNotEmpty)
                  Container(
                    margin: EdgeInsets.only(bottom: 6.h),
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.white10 : const Color(0xFFF1F5F9)),
                      borderRadius: BorderRadius.circular(6.r),
                    ),
                    child: Text(
                      orderNumber,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                  ),
                Text(
                  _tx['title']?.toString() ?? 'Pesanan',
                  style: TextStyle(
                    fontSize: 17.sp,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 6.h),
                Text(
                  _tx['price']?.toString() ?? '-',
                  style: TextStyle(
                    fontSize: 22.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF0EA5E9),
                  ),
                ),
                SizedBox(height: 12.h),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(30.r),
                    border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7.w,
                        height: 7.h,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      SizedBox(width: 7.w),
                      Text(
                        _tx['status']?.toString() ?? 'Menunggu',
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5.sp,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 14.w),
          Container(
            width: 72.w,
            height: 72.h,
            padding: EdgeInsets.all(8.w),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(18.r),
              boxShadow: [
                BoxShadow(
                  color: statusColor.withValues(alpha: 0.15),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ],
              border: Border.all(
                color: statusColor.withValues(alpha: 0.25),
                width: 1.2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12.r),
              child: _tx['image'] != null && _tx['image'].toString().startsWith('http')
                  ? CachedNetworkImage(
                      imageUrl: _tx['image'],
                      fit: BoxFit.cover,
                      memCacheWidth: 500,
                      placeholder: (ctx, url) => Container(color: Colors.grey[200]),
                      errorWidget: (ctx, url, err) => const Icon(Icons.broken_image, color: Colors.grey),
                    )
                  : Image.asset(
                      _tx['image'] ?? 'assets/images/F1.png',
                      fit: BoxFit.cover,
                      errorBuilder: (ctx, err, stack) => Icon(
                        Icons.receipt_long_rounded,
                        size: 36.sp,
                        color: const Color(0xFF0EA5E9),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGasPaymentProofCard(bool isDark, Map raw) {
    final String rawPayment =
        (raw['payment_method']?.toString() ?? _tx['payment']?.toString() ?? '')
            .toLowerCase()
            .trim();
    final bool isManualTransfer = [
      'transfer',
      'transfer_manual',
      'transfer manual',
      'bank_transfer',
      'ewallet',
    ].contains(rawPayment);

    if (!isManualTransfer) {
      return const SizedBox.shrink();
    }

    final String rawStatus = (raw['status']?.toString() ?? '').toLowerCase();
    final String uiStatus = (_tx['status']?.toString() ?? '').toLowerCase();
    final bool isPending =
        rawStatus == 'pending' || uiStatus.contains('menunggu');
    final bool isCancelPending =
        (raw['cancellation_status']?.toString() ?? '').toLowerCase() ==
        'pending';
    final String? proofOfPayment =
        (raw['proof_of_payment'] ?? raw['payment_proof'])?.toString();
    final bool hasProof =
        _localUploadedProofFile != null ||
        (proofOfPayment != null &&
            proofOfPayment.trim().isNotEmpty &&
            proofOfPayment != 'null');

    if (!_isGasOrder && !hasProof) {
      return const SizedBox.shrink();
    }

    final Color accentColor = hasProof
        ? const Color(0xFF10B981)
        : const Color(0xFFF59E0B);

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 18.h),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.w),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Icon(
                  hasProof
                      ? Icons.verified_rounded
                      : Icons.upload_file_rounded,
                  color: accentColor,
                  size: 20.sp,
                ),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasProof
                          ? 'Bukti Pembayaran Terkirim'
                          : 'Bukti Pembayaran Belum Diunggah',
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      hasProof
                          ? (isPending
                                ? 'Bukti sudah dikirim dan sedang menunggu pemeriksaan petugas.'
                                : 'Bukti pembayaran transfer telah diterima petugas.')
                          : 'Pesanan menggunakan metode transfer manual. Unggah bukti transfer agar pesanan segera diproses petugas.',
                      style: TextStyle(
                        fontSize: 11.5.sp,
                        color: isDark
                            ? Colors.white60
                            : const Color(0xFF64748B),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hasProof) ...[
            SizedBox(height: 12.h),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _showProofPreviewDialog(proofOfPayment),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF2563EB),
                  side: BorderSide(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.4),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                icon: Icon(Icons.visibility_rounded, size: 17.sp),
                label: Text(
                  'Lihat Bukti Pembayaran',
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ] else if (isPending && !isCancelPending) ...[
            SizedBox(height: 12.h),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isUploadingProof
                    ? null
                    : _pickAndUploadGasPaymentProof,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                icon: _isUploadingProof
                    ? SizedBox(
                        width: 16.w,
                        height: 16.w,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(Icons.cloud_upload_rounded, size: 18.sp),
                label: Text(
                  _isUploadingProof
                      ? 'Mengirim Bukti Pembayaran...'
                      : 'Unggah Bukti Pembayaran (Maks. 5 MB)',
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGeneralDetails(bool isDark) {
    final raw = _tx['raw_data'] is Map
        ? Map<String, dynamic>.from(_tx['raw_data'] as Map)
        : <String, dynamic>{};
    final String recipient =
        raw['full_name']?.toString() ?? raw['recipient_name']?.toString() ?? '';
    final String address =
        raw['address']?.toString() ?? raw['delivery_address']?.toString() ?? '';
    final String deliveryMethod = raw['delivery_method']?.toString() ?? '';
    final String rejectionReason = raw['rejection_reason']?.toString() ?? '';
    final int? quantity = int.tryParse(raw['quantity']?.toString() ?? '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Rincian Aktivitas',
          style: TextStyle(
            fontSize: 17.sp,
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        SizedBox(height: 16.h),
        _buildDetailRow(context, 'Kategori', _tx['category'] ?? '-', Icons.category_outlined),
        _buildDetailRow(context, 'Waktu Transaksi', _tx['date'] ?? '-', Icons.access_time_outlined),
        if (_tx['payment'] != null && _tx['payment'] != '-')
          _buildDetailRow(context, 'Metode Pembayaran', _tx['payment'], Icons.payment_outlined),
        if (_isGasOrder && quantity != null)
          _buildDetailRow(context, 'Jumlah Tabung', '$quantity Tabung', Icons.propane_tank_outlined),
        if (deliveryMethod.isNotEmpty)
          _buildDetailRow(
            context,
            'Metode Pengambilan',
            deliveryMethod.toLowerCase() == 'jemput'
                ? 'Ambil Mandiri di Pangkalan'
                : 'Diantar Kurir Desa',
            Icons.local_shipping_outlined,
          ),
        if (recipient.isNotEmpty)
          _buildDetailRow(context, 'Nama Pemesan', recipient, Icons.person_outline_rounded),
        if (address.isNotEmpty)
          _buildDetailRow(context, 'Alamat / Lokasi', address, Icons.location_on_outlined),
        if (rejectionReason.isNotEmpty && rejectionReason != 'null')
          _buildDetailRow(context, 'Catatan / Alasan Petugas', rejectionReason, Icons.info_outline_rounded),
        SizedBox(height: 16.h),
      ],
    );
  }

  Widget _buildCatatanCard(bool isDark) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: isDark ? Colors.white10 : Colors.grey[200]!),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.verified_user_outlined,
            color: const Color(0xFF0EA5E9),
            size: 22.sp,
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Text(
              'Simpan rincian aktivitas ini sebagai bukti pemesanan yang sah. Jika Anda mengalami kendala, hubungi pengelola BUMDes.',
              style: TextStyle(
                color: isDark ? Colors.white60 : Colors.grey[600],
                height: 1.5,
                fontSize: 12.sp,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStickyBottomBar(bool isDark) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        20.w,
        12.h,
        20.w,
        MediaQuery.of(context).padding.bottom + 14.h,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 80 : 20),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_canCancelOrder) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isCancellingOrder ? null : _confirmAndCancelOrder,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFEF4444),
                  side: BorderSide(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.45),
                  ),
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                ),
                icon: _isCancellingOrder
                    ? SizedBox(
                        width: 16.w,
                        height: 16.w,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFFEF4444),
                        ),
                      )
                    : Icon(Icons.cancel_outlined, size: 18.sp),
                label: Text(
                  _isCancellingOrder
                      ? 'Membatalkan Pesanan...'
                      : 'Batalkan Pesanan',
                  style: TextStyle(
                    fontSize: 13.5.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            SizedBox(height: 10.h),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isLoadingReceipt ? null : _openReceipt,
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: EdgeInsets.symmetric(vertical: 15.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16.r),
                ),
              ),
              icon: _isLoadingReceipt
                  ? SizedBox(
                      width: 18.w,
                      height: 18.w,
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      Icons.receipt_long_rounded,
                      size: 18.sp,
                    ),
              label: Text(
                _isLoadingReceipt
                    ? 'Memuat Struk Digital...'
                    : 'Unduh Struk Digital',
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openReceipt() async {
    final statusColor = _getStatusColor(_tx['status']?.toString() ?? '');
    final raw = _tx['raw_data'] is Map
        ? Map<String, dynamic>.from(_tx['raw_data'] as Map)
        : <String, dynamic>{};

    String orderNumber =
        raw['order_number']?.toString() ??
        _tx['id']?.toString() ??
        'TRX-12345';
    String itemName = _tx['title']?.toString() ?? 'Layanan';
    int qty = int.tryParse(raw['quantity']?.toString() ?? '1') ?? 1;
    String paymentMethod = _tx['payment']?.toString() ?? 'Tunai';
    String totalPayment = _tx['price']?.toString() ?? 'Rp 0';
    String pricePerItem = _tx['price']?.toString() ?? 'Rp 0';
    final int? rawUnitPrice = int.tryParse(
      (raw['price']?.toString() ?? '').replaceAll('.00', ''),
    );
    if (rawUnitPrice != null && rawUnitPrice > 0) {
      pricePerItem = NumberFormat.currency(
        locale: 'id_ID',
        symbol: 'Rp ',
        decimalDigits: 0,
      ).format(rawUnitPrice);
    }

    // Untuk pesanan Gas, sinkronkan nomor struk dari endpoint GET /api/gas/receipt/{id}
    final orderId = raw['id'] ?? _tx['id'];
    if (_isGasOrder && orderId != null) {
      setState(() => _isLoadingReceipt = true);
      try {
        final prefs = await SharedPreferences.getInstance();
        final token = prefs.getString('auth_token');
        if (token != null) {
          final res = await http
              .get(
                Uri.parse('${ApiConfig.baseUrl}/api/gas/receipt/$orderId'),
                headers: {
                  'Authorization': 'Bearer $token',
                  'Accept': 'application/json',
                },
              )
              .timeout(const Duration(seconds: 6));
          if (res.statusCode == 200) {
            final body = json.decode(res.body);
            final rData = body['data'];
            if (rData is Map) {
              orderNumber =
                  rData['receipt_number']?.toString() ??
                  rData['order_number']?.toString() ??
                  orderNumber;
              itemName = rData['item_name']?.toString() ?? itemName;
              qty = int.tryParse(rData['quantity']?.toString() ?? '') ?? qty;
              paymentMethod =
                  rData['payment_method']?.toString() ?? paymentMethod;
              final int? apiTotal = int.tryParse(
                (rData['total_amount']?.toString() ?? '').replaceAll('.00', ''),
              );
              if (apiTotal != null && apiTotal > 0) {
                totalPayment = NumberFormat.currency(
                  locale: 'id_ID',
                  symbol: 'Rp ',
                  decimalDigits: 0,
                ).format(apiTotal);
              }
            }
          }
        }
      } catch (_) {
        // Fallback ke data lokal jika sedang luring
      } finally {
        if (mounted) setState(() => _isLoadingReceipt = false);
      }
    }

    if (!mounted) return;
    final String recipientName =
        raw['full_name']?.toString() ??
        raw['recipient_name']?.toString() ??
        'Warga Desa';
    final String accountEmail =
        raw['email']?.toString() ?? 'warga@siladesbeng.desa.id';
    final String address =
        raw['address']?.toString() ??
        raw['delivery_address']?.toString() ??
        'Kecamatan Bengkalis';
    final String deliveryLabel =
        (raw['delivery_method']?.toString().toLowerCase() == 'jemput')
        ? 'Ambil Mandiri'
        : 'Diantar';

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TransactionReceiptPage(
          orderNumber: orderNumber,
          orderTime: _tx['date'] ?? '-',
          accountName: recipientName,
          accountEmail: accountEmail,
          recipientName: recipientName,
          address: address,
          deliveryMethod: deliveryLabel,
          paymentTime: _tx['date'] ?? '-',
          paymentMethod: paymentMethod,
          totalPayment: totalPayment,
          status: _tx['status'] ?? 'Menunggu',
          statusColor: statusColor,
          itemName: itemName,
          qty: qty,
          pricePerItem: pricePerItem,
          type: _tx['category'] ?? 'Layanan',
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    BuildContext context,
    String title,
    String value,
    IconData icon,
  ) {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: EdgeInsets.all(10.w),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: Colors.white.withAlpha(10)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(8),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(icon, color: Theme.of(context).primaryColor, size: 20.sp),
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: TextStyle(color: Colors.grey[500], fontSize: 12.sp),
                ),
                SizedBox(height: 4.h),
                Text(
                  value,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14.sp,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
