import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:siladesbeng_mobile/widgets/custom_cached_image.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/features/rental/rental_ticket_page.dart';
import 'package:siladesbeng_mobile/services/rental_service.dart';
import 'package:siladesbeng_mobile/services/saldo_alamat_service.dart';
import 'package:siladesbeng_mobile/core/verification_guard.dart';

class RentalBookingPage extends StatefulWidget {
  final dynamic item;
  final String? category;
  final int? initialDuration;
  const RentalBookingPage({
    super.key,
    required this.item,
    this.category,
    this.initialDuration,
  });

  @override
  State<RentalBookingPage> createState() => _RentalBookingPageState();
}

class _RentalBookingPageState extends State<RentalBookingPage> {
  int _durationDays = 1;
  DateTime _startDate = DateUtils.dateOnly(DateTime.now());
  String _paymentCategory = 'tunai';
  String? _selectedBank;
  String? _selectedEWallet;
  File? _paymentProofFile;
  Map<String, dynamic>? _regionPaymentInfo;

  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _waController = TextEditingController();
  final _notesController = TextEditingController();

  String _driverOption = 'sendiri';
  String _eventCategory = 'sosial';
  String _rentalDeliveryMethod = 'antar';
  bool _sopAccepted = false;
  String _billingBasis = 'per_day';
  final bool _needsAdditionalFacilities = false;
  bool _isSubmitting = false;
  final RentalService _rentalService = RentalService();

  final List<String> _bankOptions = [
    'bank_transfer_bca',
    'bank_transfer_bri',
    'bank_transfer_bni',
    'bank_transfer_mandiri',
  ];

  final List<String> _eWalletOptions = ['qris', 'gopay'];

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  bool get _isMobil {
    final itemType = widget.item['type']?.toString().toLowerCase() ?? 'alat';
    final cat = (widget.category ?? widget.item['category'] ?? '')
        .toString()
        .toLowerCase();
    return itemType == 'mobil' || cat.contains('mobil');
  }

  bool get _isFasilitas {
    final itemType = widget.item['type']?.toString().toLowerCase() ?? 'alat';
    final cat = (widget.category ?? widget.item['category'] ?? '')
        .toString()
        .toLowerCase();
    return itemType == 'fasilitas' || cat.contains('fasilitas');
  }

  bool get _isSewaAlat => !_isMobil && !_isFasilitas;

  int _parseIntVal(dynamic val, [int fallback = 0]) {
    if (val == null) return fallback;
    if (val is int) return val;
    if (val is num) return val.toInt();
    return int.tryParse(val.toString()) ??
        (double.tryParse(val.toString())?.toInt() ?? fallback);
  }

  int _calculateTotalPrice() {
    if (_isFasilitas && _eventCategory == 'sosial') {
      return 0;
    }

    if (_isSewaAlat &&
        widget.item['package_items'] is List &&
        (widget.item['package_items'] as List).isNotEmpty) {
      final List<dynamic> rawItems = widget.item['package_items'] as List;
      final bool hasPerItemPrices = rawItems.every(
        (e) => e is Map && e['price'] != null,
      );
      if (hasPerItemPrices) {
        int sum = 0;
        for (final entry in rawItems) {
          final map = entry as Map;
          final int unitPrice = _parseIntVal(map['price']);
          final int qty = _parseIntVal(map['quantity'], 1);
          final String basis =
              map['billing_basis']?.toString() ?? _billingBasis;
          final int multiplier = basis == 'per_activity' ? 1 : _durationDays;
          sum += unitPrice * qty * multiplier;
        }
        return sum;
      }
    }

    final int pricePerUnit = _parseIntVal(widget.item['price']);
    if (_isSewaAlat && _billingBasis == 'per_activity') {
      return pricePerUnit;
    }
    return pricePerUnit * _durationDays;
  }

  String _summaryCostLabel() {
    if (_isSewaAlat) {
      if (widget.item['package_items'] is List &&
          (widget.item['package_items'] as List).length > 1) {
        final bases = (widget.item['package_items'] as List)
            .whereType<Map>()
            .map((e) => e['billing_basis']?.toString() ?? 'per_day')
            .toSet();
        if (bases.length == 1 && bases.first == 'per_activity') {
          return 'Biaya Sewa (Per Kegiatan)';
        }
        if (bases.length > 1) {
          return 'Biaya Sewa ($_durationDays Hari / Per Kegiatan)';
        }
      } else if (_billingBasis == 'per_activity') {
        return 'Biaya Sewa (Per Kegiatan)';
      }
    }
    return 'Biaya Sewa ($_durationDays Hari)';
  }

  bool get _isBbmProvided {
    final bbm =
        (widget.item['bbm_ditanggung'] ??
                widget.item['bbm'] ??
                widget.item['bahan_bakar'] ??
                '')
            .toString()
            .toLowerCase();
    return bbm.contains('pengelola') ||
        bbm.contains('termasuk') ||
        bbm.contains('disediakan') ||
        bbm.contains('gratis');
  }

  @override
  void initState() {
    super.initState();
    _durationDays = widget.initialDuration ?? 1;
    _startDate = DateUtils.dateOnly(DateTime.now());
    _billingBasis = widget.item['billing_basis']?.toString() ?? 'per_day';
    _loadUserData();
    _loadPaymentInfo();

    if (_isMobil) {
      final opsi = (widget.item['opsi_supir'] ?? '').toString().toLowerCase();
      if (opsi.contains('supir') &&
          !opsi.contains('lepas') &&
          !opsi.contains('bebas')) {
        _driverOption = 'supir';
      }
    }
  }

  Future<void> _loadPaymentInfo() async {
    if (widget.item['payment_info'] is Map) {
      setState(() {
        _regionPaymentInfo = Map<String, dynamic>.from(
          widget.item['payment_info'] as Map,
        );
      });
      return;
    }
    if (widget.item['region'] is Map &&
        widget.item['region']['payment_info'] is Map) {
      setState(() {
        _regionPaymentInfo = Map<String, dynamic>.from(
          widget.item['region']['payment_info'] as Map,
        );
      });
      return;
    }

    final int? itemId = int.tryParse(widget.item['id']?.toString() ?? '');
    if (itemId == null || itemId <= 0) return;

    final String itemType =
        widget.item['type']?.toString().toLowerCase() ?? 'alat';
    final String cat = (widget.category ?? '').toLowerCase();

    Map<String, dynamic> detailRes;
    if (itemType == 'mobil' || cat.contains('mobil')) {
      detailRes = await _rentalService.getMobilDetail(itemId);
    } else if (itemType == 'fasilitas' || cat.contains('fasilitas')) {
      detailRes = await _rentalService.getFasilitasDetail(itemId);
    } else {
      detailRes = await _rentalService.getRentalItemDetail(itemId);
    }

    if (detailRes['status'] == 'success' && detailRes['data'] is Map) {
      final data = detailRes['data'] as Map;
      if (mounted) {
        setState(() {
          if (data['payment_info'] is Map) {
            _regionPaymentInfo = Map<String, dynamic>.from(
              data['payment_info'] as Map,
            );
          }
          if (data['billing_basis'] != null &&
              data['billing_basis'].toString().isNotEmpty) {
            _billingBasis = data['billing_basis'].toString();
          }
        });
      }
    }
  }

  Future<void> _pickPaymentProof() async {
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
                'Unggah Bukti Pembayaran',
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
      if (!mounted) return;
      setState(() => _paymentProofFile = file);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal mengambil foto bukti pembayaran.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Tanggal selesai mengikuti konvensi yang sudah dipakai backend:
  /// tanggal mulai + jumlah hari sewa.
  DateTime get _endDate => _startDate.add(Duration(days: _durationDays));

  String _formatDate(DateTime date) =>
      DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(date);

  Future<void> _pickStartDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate.isBefore(today) ? today : _startDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Pilih tanggal mulai sewa',
      confirmText: 'Pilih',
      cancelText: 'Batal',
    );
    if (picked != null && mounted) {
      setState(() => _startDate = DateUtils.dateOnly(picked));
    }
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _nameController.text = prefs.getString('profile_name') ?? '';
        final phone = prefs.getString('profile_phone') ?? '';
        if (phone.isNotEmpty) {
          _waController.text = phone;
        }
      });
    }

    // Fetch primary address
    final service = SaldoAlamatService();
    final res = await service.getAlamat();
    if (res['success'] == true && res['data'] != null) {
      final List alamatList = res['data'];
      final primary = alamatList.firstWhere(
        (a) => a['is_utama'] == true || a['is_utama'] == 1,
        orElse: () => null,
      );
      if (primary != null) {
        final parts = <String>[];
        if (primary['detail_alamat'] != null && primary['detail_alamat'].toString().isNotEmpty) {
          parts.add(primary['detail_alamat']);
        }
        if (primary['rt'] != null && primary['rt'].toString().isNotEmpty) {
          parts.add('RT ${primary['rt']}');
        }
        if (primary['rw'] != null && primary['rw'].toString().isNotEmpty) {
          parts.add('RW ${primary['rw']}');
        }
        if (primary['region'] != null && primary['region']['name'] != null) {
          parts.add(primary['region']['name']);
        }
        if (primary['kode_pos'] != null && primary['kode_pos'].toString().isNotEmpty) {
          parts.add(primary['kode_pos'].toString());
        }
        
        String fullAddr = '${primary['nama_penerima'] ?? ''} - ${primary['no_telepon'] ?? ''}\n${parts.join(', ')}';
        if (primary['patokan'] != null && primary['patokan'].toString().isNotEmpty) {
          fullAddr += '\nPatokan: ${primary['patokan']}';
        }
        if (mounted) {
          setState(() {
            _addressController.text = fullAddr;
          });
        }
      }
    }
  }

  String _formatBankName(String val) {
    switch (val) {
      case 'bank_transfer_bca':
        return 'BCA Virtual Account';
      case 'bank_transfer_bri':
        return 'BRI Virtual Account';
      case 'bank_transfer_bni':
        return 'BNI Virtual Account';
      case 'bank_transfer_mandiri':
        return 'Mandiri Virtual Account';
      default:
        return val;
    }
  }

  String _formatEWalletName(String val) {
    switch (val) {
      case 'qris':
        return 'QRIS (All E-Wallet)';
      case 'gopay':
        return 'GoPay';
      default:
        return val;
    }
  }

  Widget _buildPaymentLogo(
    String key, {
    double width = 46,
    double height = 26,
  }) {
    String? assetPath;
    switch (key.toLowerCase()) {
      case 'bank_transfer_bca':
      case 'bca':
        assetPath = 'assets/images/banks/bca.png';
        break;
      case 'bank_transfer_bri':
      case 'bri':
        assetPath = 'assets/images/banks/bri.png';
        break;
      case 'bank_transfer_bni':
      case 'bni':
        assetPath = 'assets/images/banks/bni.png';
        break;
      case 'bank_transfer_mandiri':
      case 'mandiri':
        assetPath = 'assets/images/banks/mandiri.png';
        break;
      case 'gopay':
        assetPath = 'assets/images/banks/gopay.png';
        break;
    }

    if (assetPath != null) {
      return Container(
        width: width,
        height: height,
        padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6.r),
          border: Border.all(color: Colors.grey.shade300, width: 0.8),
        ),
        child: Image.asset(
          assetPath,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) =>
              Icon(Icons.account_balance, size: 16.sp, color: Colors.blue),
        ),
      );
    }

    if (key.toLowerCase().contains('qris')) {
      return Container(
        width: width,
        height: height,
        padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 3.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6.r),
          border: Border.all(color: Colors.grey.shade300, width: 0.8),
        ),
        child: SvgPicture.asset(
          'assets/images/banks/qris.svg',
          fit: BoxFit.contain,
        ),
      );
    }

    // Default icon badge for generic fallback
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6.r),
        border: Border.all(color: Colors.grey.shade300, width: 0.8),
      ),
      child: Center(
        child: Icon(Icons.account_balance, size: 16.sp, color: Colors.blue),
      ),
    );
  }

  void _showPaymentPicker() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(24.r),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Sheet Handle
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2.r),
                        ),
                      ),
                    ),
                    SizedBox(height: 16.h),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Pilih Metode Pembayaran',
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.close_rounded, size: 20.sp),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    SizedBox(height: 12.h),

                    // Option 1: Bayar Tunai (COD / Di Kantor)
                    _buildModalPaymentItem(
                      iconWidget: Container(
                        padding: EdgeInsets.all(6.w),
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: Icon(
                          Icons.payments_outlined,
                          color: primaryColor,
                          size: 20.sp,
                        ),
                      ),
                      title: 'Bayar Tunai',
                      subtitle:
                          'Bayar saat serah terima alat / di kantor BUMDes',
                      isSelected: _paymentCategory == 'tunai',
                      onTap: () {
                        setState(() {
                          _paymentCategory = 'tunai';
                          _selectedBank = null;
                          _selectedEWallet = null;
                        });
                        Navigator.pop(context);
                      },
                    ),

                    SizedBox(height: 10.h),

                    // Option 2: Bank Transfer (Virtual Account)
                    Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: _paymentCategory == 'bank'
                              ? primaryColor
                              : (isDark
                                    ? Colors.white10
                                    : Colors.grey.withValues(alpha: 0.15)),
                          width: _paymentCategory == 'bank' ? 1.5 : 1,
                        ),
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: _paymentCategory == 'bank',
                        leading:
                            _paymentCategory == 'bank' && _selectedBank != null
                            ? _buildPaymentLogo(_selectedBank!)
                            : Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: primaryColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(
                                  Icons.account_balance_outlined,
                                  color: primaryColor,
                                  size: 20.sp,
                                ),
                              ),
                        title: Text(
                          _paymentCategory == 'bank' && _selectedBank != null
                              ? _formatBankName(_selectedBank!)
                              : 'Transfer Bank (Virtual Account)',
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.bold,
                            color: _paymentCategory == 'bank'
                                ? primaryColor
                                : null,
                          ),
                        ),
                        subtitle: Text(
                          'BCA, BRI, BNI, Mandiri',
                          style: TextStyle(
                            fontSize: 11.5.sp,
                            color: isDark ? Colors.white38 : Colors.grey[500],
                          ),
                        ),
                        children: _bankOptions.map((bank) {
                          final isBankActive =
                              _paymentCategory == 'bank' &&
                              _selectedBank == bank;
                          return ListTile(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16.w,
                              vertical: 2.h,
                            ),
                            leading: _buildPaymentLogo(bank),
                            title: Text(
                              _formatBankName(bank),
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: isBankActive
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                                color: isBankActive
                                    ? primaryColor
                                    : (isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B)),
                              ),
                            ),
                            trailing: isBankActive
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: primaryColor,
                                    size: 18.sp,
                                  )
                                : null,
                            onTap: () {
                              setState(() {
                                _paymentCategory = 'bank';
                                _selectedBank = bank;
                                _selectedEWallet = null;
                              });
                              Navigator.pop(context);
                            },
                          );
                        }).toList(),
                      ),
                    ),

                    SizedBox(height: 10.h),

                    // Option 3: E-Wallet / QRIS
                    Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: _paymentCategory == 'ewallet'
                              ? primaryColor
                              : (isDark
                                    ? Colors.white10
                                    : Colors.grey.withValues(alpha: 0.15)),
                          width: _paymentCategory == 'ewallet' ? 1.5 : 1,
                        ),
                      ),
                      child: ExpansionTile(
                        initiallyExpanded: _paymentCategory == 'ewallet',
                        leading:
                            _paymentCategory == 'ewallet' &&
                                _selectedEWallet != null
                            ? _buildPaymentLogo(_selectedEWallet!)
                            : Container(
                                padding: EdgeInsets.all(6.w),
                                decoration: BoxDecoration(
                                  color: primaryColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8.r),
                                ),
                                child: Icon(
                                  Icons.qr_code_scanner_rounded,
                                  color: primaryColor,
                                  size: 20.sp,
                                ),
                              ),
                        title: Text(
                          _paymentCategory == 'ewallet' &&
                                  _selectedEWallet != null
                              ? _formatEWalletName(_selectedEWallet!)
                              : 'E-Wallet / QRIS',
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.bold,
                            color: _paymentCategory == 'ewallet'
                                ? primaryColor
                                : null,
                          ),
                        ),
                        subtitle: Text(
                          'QRIS Instant, GoPay',
                          style: TextStyle(
                            fontSize: 11.5.sp,
                            color: isDark ? Colors.white38 : Colors.grey[500],
                          ),
                        ),
                        children: _eWalletOptions.map((wallet) {
                          final isWalletActive =
                              _paymentCategory == 'ewallet' &&
                              _selectedEWallet == wallet;
                          return ListTile(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 16.w,
                              vertical: 2.h,
                            ),
                            leading: _buildPaymentLogo(wallet),
                            title: Text(
                              _formatEWalletName(wallet),
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: isWalletActive
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                                color: isWalletActive
                                    ? primaryColor
                                    : (isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B)),
                              ),
                            ),
                            trailing: isWalletActive
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: primaryColor,
                                    size: 18.sp,
                                  )
                                : null,
                            onTap: () {
                              setState(() {
                                _paymentCategory = 'ewallet';
                                _selectedEWallet = wallet;
                                _selectedBank = null;
                              });
                              Navigator.pop(context);
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildModalPaymentItem({
    required Widget iconWidget,
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: isSelected
              ? primaryColor
              : (isDark ? Colors.white10 : Colors.grey.withValues(alpha: 0.15)),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 4.h),
        leading: iconWidget,
        title: Text(
          title,
          style: TextStyle(
            fontSize: 14.sp,
            fontWeight: FontWeight.bold,
            color: isSelected ? primaryColor : null,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 11.5.sp,
            color: isDark ? Colors.white38 : Colors.grey[500],
          ),
        ),
        trailing: isSelected
            ? Icon(Icons.check_circle_rounded, color: primaryColor, size: 18.sp)
            : null,
      ),
    );
  }

  String _getSelectedPaymentLabel() {
    if (_paymentCategory == 'tunai') {
      return 'Bayar Tunai';
    } else if (_paymentCategory == 'bank') {
      return _selectedBank != null
          ? _formatBankName(_selectedBank!)
          : 'Pilih Bank Virtual Account';
    } else if (_paymentCategory == 'ewallet') {
      return _selectedEWallet != null
          ? _formatEWalletName(_selectedEWallet!)
          : 'Pilih QRIS / E-Wallet';
    }
    return 'Pilih Metode Pembayaran';
  }

  Widget _getSelectedPaymentLeadingWidget() {
    final primaryColor = Theme.of(context).primaryColor;

    if (_paymentCategory == 'tunai') {
      return Container(
        padding: EdgeInsets.all(8.w),
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Icon(Icons.payments_outlined, color: primaryColor, size: 20.sp),
      );
    } else if (_paymentCategory == 'bank' && _selectedBank != null) {
      return _buildPaymentLogo(_selectedBank!, width: 44, height: 26);
    } else if (_paymentCategory == 'ewallet' && _selectedEWallet != null) {
      return _buildPaymentLogo(_selectedEWallet!, width: 44, height: 26);
    }
    return Container(
      padding: EdgeInsets.all(8.w),
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Icon(Icons.payment_rounded, color: primaryColor, size: 20.sp),
    );
  }

  Future<void> _submitBooking() async {
    final canProceed = await VerificationGuard.ensureVerified(
      context,
      serviceName: 'layanan penyewaan',
    );
    if (!canProceed || !mounted) return;

    final String itemType =
        widget.item['type']?.toString().toLowerCase() ?? 'alat';
    final String cat = widget.category?.toLowerCase() ?? '';
    final bool isFasilitas = _isFasilitas;
    final bool isMobilLepasKunci = _isMobil && _driverOption == 'sendiri';
    final bool isRentalSelfPickup =
        _isSewaAlat && _rentalDeliveryMethod == 'jemput';
    final bool needsAddress =
        !isFasilitas && !isMobilLepasKunci && !isRentalSelfPickup;

    if (_nameController.text.trim().isEmpty ||
        _waController.text.trim().isEmpty ||
        (needsAddress && _addressController.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !needsAddress
                ? 'Mohon lengkapi Data Penyewa (Nama dan Nomor WhatsApp)'
                : 'Mohon lengkapi Data Penyewa (Nama, WA, dan Alamat)',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_isSewaAlat && _notesController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mohon isi keperluan atau tujuan penyewaan alat.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (_isSewaAlat && !_sopAccepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Silakan centang persetujuan ketentuan dan SOP penyewaan alat terlebih dahulu.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final int itemId = int.tryParse(widget.item['id']?.toString() ?? '1') ?? 1;
    final int total = _calculateTotalPrice();

    if (total > 0 && _paymentCategory == 'bank' && _selectedBank == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pilih Bank tujuan transfer'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    if (total > 0 &&
        _paymentCategory == 'ewallet' &&
        _selectedEWallet == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Silakan pilih opsi E-Wallet / QRIS'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    String paymentMethod = 'tunai';
    if (_paymentCategory == 'bank') {
      paymentMethod = 'transfer';
    } else if (_paymentCategory == 'ewallet') {
      paymentMethod = _isSewaAlat ? 'ewallet' : 'transfer';
    }

    if (total > 0 &&
        paymentMethod != 'tunai' &&
        _paymentProofFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Silakan unggah foto bukti pembayaran terlebih dahulu (maks. 5 MB).',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final apiDateFormat = DateFormat('yyyy-MM-dd');
    final String startDate = apiDateFormat.format(_startDate);
    final String endDate = apiDateFormat.format(_endDate);

    Map<String, dynamic> result;

    final List<Map<String, dynamic>> packageItems =
        widget.item['package_items'] is List
        ? List<Map<String, dynamic>>.from(
            (widget.item['package_items'] as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          )
        : <Map<String, dynamic>>[];

    final String finalRentalAddress = isRentalSelfPickup
        ? 'Ambil Mandiri di Kantor BUMDes'
        : _addressController.text.trim();

    if (widget.item['is_package'] == true || packageItems.length > 1) {
      final List<Map<String, dynamic>> resolvedItems = packageItems.isNotEmpty
          ? packageItems
          : [
              {'barang_id': itemId, 'quantity': 1},
            ];
      result = await _rentalService.bookPackage(
        items: resolvedItems,
        startDate: startDate,
        endDate: endDate,
        recipientName: _nameController.text.trim(),
        deliveryAddress: finalRentalAddress,
        deliveryMethod: _rentalDeliveryMethod,
        paymentMethod: paymentMethod,
        rentalPurpose: _notesController.text.trim(),
        paymentProofPath: _paymentProofFile?.path,
        sopAccepted: _sopAccepted,
      );
    } else if (itemType == 'mobil' || cat.contains('mobil')) {
      final bool isWithDriver = _driverOption != 'sendiri';
      final String deliveryMethod = isWithDriver ? 'antar' : 'jemput';
      final String finalAddress = isWithDriver
          ? _addressController.text.trim()
          : 'Pengambilan Mandiri di Kantor Pengelola / BUMDes (Lepas Kunci)';

      result = await _rentalService.bookMobil(
        mobilId: itemId,
        startDate: startDate,
        endDate: endDate,
        recipientName: _nameController.text.trim(),
        deliveryAddress: finalAddress,
        deliveryMethod: deliveryMethod,
        paymentMethod: paymentMethod,
        rentalPurpose: _notesController.text.trim(),
        denganSupir: isWithDriver,
        paymentProofPath: _paymentProofFile?.path,
      );
    } else if (isFasilitas) {
      result = await _rentalService.bookFasilitas(
        fasilitasId: itemId,
        startDate: startDate,
        endDate: endDate,
        recipientName: _nameController.text.trim(),
        deliveryAddress: widget.item['location']?.toString(),
        rentalPurpose: _notesController.text.trim(),
        jenisAcara: _eventCategory,
        butuhGudang: _needsAdditionalFacilities,
        paymentMethod: total > 0 ? paymentMethod : null,
        paymentProofPath: total > 0 ? _paymentProofFile?.path : null,
      );
    } else {
      final int singleQty = packageItems.isNotEmpty
          ? (int.tryParse(packageItems.first['quantity']?.toString() ?? '1') ??
                1)
          : 1;
      result = await _rentalService.bookRentalItem(
        barangId: itemId,
        quantity: singleQty,
        startDate: startDate,
        endDate: endDate,
        recipientName: _nameController.text.trim(),
        deliveryAddress: finalRentalAddress,
        deliveryMethod: _rentalDeliveryMethod,
        paymentMethod: paymentMethod,
        rentalPurpose: _notesController.text.trim(),
        paymentProofPath: _paymentProofFile?.path,
        sopAccepted: _sopAccepted,
      );
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result['status'] == 'success') {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 400),
          pageBuilder: (context, animation, secondaryAnimation) =>
              RentalTicketPage(
                itemName: widget.item['name'] ?? 'Penyewaan',
                renterName: _nameController.text,
                eventType: _eventCategory == 'sosial'
                    ? 'Sosial (Gratis)'
                    : 'Pribadi (Berbayar)',
                needsLogistics: _needsAdditionalFacilities,
                totalPrice: total,
                durationDays: _durationDays,
                driverName: (_isMobil && _driverOption != 'sendiri')
                    ? (widget.item['nama_supir'] ?? 'Supir Pengelola')
                    : null,
                driverPhone:
                    widget.item['kontak_supir'] ??
                    widget.item['phone'] ??
                    widget.item['telepon'],
              ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curve = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutQuart,
            );
            return FadeTransition(
              opacity: curve,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0.0, 0.05),
                  end: Offset.zero,
                ).animate(curve),
                child: child,
              ),
            );
          },
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Gagal membuat pesanan'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    final String itemType =
        widget.item['type']?.toString().toLowerCase() ?? 'alat';
    final String cat = widget.category?.toLowerCase() ?? '';
    final int total = _calculateTotalPrice();

    String pageTitle = 'Penyewaan Alat';
    if (itemType == 'mobil' || cat.contains('mobil')) {
      pageTitle = 'Penyewaan Kendaraan';
    }
    if (itemType == 'fasilitas' || cat.contains('fasilitas')) {
      pageTitle = 'Penyewaan Fasilitas';
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          pageTitle,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 17.sp,
            letterSpacing: 0.3,
          ),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: const Color(0xFF2563EB),
        iconTheme: const IconThemeData(color: Colors.white),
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
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        children: [
          // 1. Detail Produk Card
          _buildSectionHeader('Detail Produk'),
          SizedBox(height: 8.h),
          Container(
            padding: EdgeInsets.all(14.w),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: isDark
                    ? Colors.white10
                    : Colors.grey.withValues(alpha: 0.15),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12.r),
                    child:
                        (widget.item['image'] != null &&
                            widget.item['image'].toString().isNotEmpty)
                        ? CustomCachedImage(
                            widget.item['image'],
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.inventory_2_outlined,
                              color: Colors.grey[400],
                            ),
                          )
                        : Icon(
                            Icons.inventory_2_outlined,
                            color: Colors.grey[400],
                          ),
                  ),
                ),
                SizedBox(width: 14.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.item['name'] ?? 'Item',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5.sp,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1E293B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        '${_currencyFormat.format(_parseIntVal(widget.item['price']))} ${_isSewaAlat && _billingBasis == 'per_activity' ? '/ Kegiatan' : '/ Hari'}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5.sp,
                          color: primaryColor,
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        'Tarif Resmi BUMDes',
                        style: TextStyle(
                          fontSize: 11.sp,
                          color: isDark ? Colors.white38 : Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
                // Duration Stepper
                Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(16.r),
                    border: Border.all(
                      color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.horizontal(
                          left: Radius.circular(16.r),
                        ),
                        onTap: () {
                          if (_durationDays > 1) {
                            setState(() => _durationDays--);
                          }
                        },
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 8.h,
                          ),
                          child: Icon(
                            Icons.remove_rounded,
                            size: 18.sp,
                            color: _durationDays > 1
                                ? primaryColor
                                : Colors.grey,
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8.w),
                        child: Text(
                          '$_durationDays Hari',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.sp,
                            color: primaryColor,
                          ),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.horizontal(
                          right: Radius.circular(16.r),
                        ),
                        onTap: () {
                          setState(() => _durationDays++);
                        },
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 8.h,
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            size: 18.sp,
                            color: primaryColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: 18.h),

          // 2. Jadwal Sewa
          _buildSectionHeader('Jadwal Sewa'),
          SizedBox(height: 8.h),
          _buildSchedulePicker(isDark, primaryColor),

          SizedBox(height: 18.h),

          // 3. Data Penyewa Section
          _buildSectionHeader('Data Penyewa'),
          SizedBox(height: 8.h),
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: isDark
                    ? Colors.white10
                    : Colors.grey.withValues(alpha: 0.15),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCleanTextField(
                  controller: _nameController,
                  label: 'Nama Lengkap Penyewa',
                  prefixIcon: Icons.person_outline_rounded,
                ),
                SizedBox(height: 12.h),
                _buildCleanTextField(
                  controller: _waController,
                  label: 'Nomor WhatsApp / HP',
                  hint: '08123456789',
                  prefixIcon: Icons.phone_android_rounded,
                  keyboardType: TextInputType.phone,
                ),
                SizedBox(height: 12.h),
                if (itemType == 'fasilitas' || cat.contains('fasilitas')) ...[
                  Container(
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(
                        alpha: isDark ? 0.15 : 0.08,
                      ),
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(
                        color: Colors.blue.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_city_rounded,
                          color: primaryColor,
                          size: 22.sp,
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Lokasi Fasilitas',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.grey[600],
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                widget.item['location'] ??
                                    'Gedung / Area Fasilitas Desa SegiDaerah',
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (_isMobil) ...[
                  // 1. Pilihan Layanan Supir
                  SizedBox(height: 4.h),
                  Text(
                    'Pilihan Layanan Supir',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.grey[800],
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Setir Sendiri',
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          selected: _driverOption == 'sendiri',
                          onSelected: (val) =>
                              setState(() => _driverOption = 'sendiri'),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Dengan Supir',
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          selected: _driverOption != 'sendiri',
                          onSelected: (val) =>
                              setState(() => _driverOption = 'supir'),
                        ),
                      ),
                    ],
                  ),

                  SizedBox(height: 12.h),

                  // 2. Ketentuan Bahan Bakar (BBM / Bensin)
                  Container(
                    padding: EdgeInsets.all(12.w),
                    decoration: BoxDecoration(
                      color: _isBbmProvided
                          ? const Color(0xFF10B981).withValues(alpha: 0.08)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14.r),
                      border: Border.all(
                        color: _isBbmProvided
                            ? const Color(0xFF10B981).withValues(alpha: 0.25)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.local_gas_station_rounded,
                          size: 22.sp,
                          color: _isBbmProvided
                              ? const Color(0xFF10B981)
                              : const Color(0xFFF59E0B),
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isBbmProvided
                                    ? 'BBM Disediakan Pengelola (Termasuk Bensin)'
                                    : 'BBM Ditanggung Penyewa',
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  fontWeight: FontWeight.bold,
                                  color: _isBbmProvided
                                      ? (isDark
                                            ? const Color(0xFF34D399)
                                            : const Color(0xFF047857))
                                      : (isDark
                                            ? const Color(0xFFFBBF24)
                                            : const Color(0xFFB45309)),
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                _isBbmProvided
                                    ? 'Biaya bahan bakar/bensin sudah termasuk ke dalam paket layanan operasional kendaraan ini.'
                                    : 'Bahan bakar selama masa sewa menjadi tanggung jawab warga. Kendaraan diserahterimakan dan dikembalikan pada posisi bensin yang sama.',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.grey[700],
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: 14.h),

                  // 3. Logika Logistik / Alamat Berdasarkan Opsi Supir
                  if (_driverOption == 'sendiri')
                    Container(
                      padding: EdgeInsets.all(12.w),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14.r),
                        border: Border.all(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.store_mall_directory_rounded,
                            color: const Color(0xFF2563EB),
                            size: 22.sp,
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pengambilan Mandiri (Lepas Kunci)',
                                  style: TextStyle(
                                    fontSize: 12.sp,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                SizedBox(height: 3.h),
                                Text(
                                  'Kendaraan diambil mandiri di Kantor Pengelola / BUMDes Desa. Wajib membawa fisik KTP & SIM asli yang masih berlaku saat serah terima kunci.',
                                  style: TextStyle(
                                    fontSize: 11.sp,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.grey[700],
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _buildCleanTextField(
                      controller: _addressController,
                      label: 'Titik Penjemputan Rombongan / Alamat Warga',
                      hint:
                          'Alamat lengkap RT/RW atau nama jalan tempat supir menjemput',
                      prefixIcon: Icons.location_on_outlined,
                      maxLines: 2,
                    ),
                ] else ...[
                  Text(
                    'Metode Penerimaan Alat',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white60 : Colors.grey[700],
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Diantar Petugas',
                              style: TextStyle(fontSize: 12.sp),
                            ),
                          ),
                          selected: _rentalDeliveryMethod == 'antar',
                          onSelected: (_) =>
                              setState(() => _rentalDeliveryMethod = 'antar'),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Ambil Sendiri',
                              style: TextStyle(fontSize: 12.sp),
                            ),
                          ),
                          selected: _rentalDeliveryMethod == 'jemput',
                          onSelected: (_) =>
                              setState(() => _rentalDeliveryMethod = 'jemput'),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  if (_rentalDeliveryMethod == 'jemput')
                    Container(
                      padding: EdgeInsets.all(12.w),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB)
                            .withValues(alpha: isDark ? 0.14 : 0.06),
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color: const Color(0xFF2563EB)
                              .withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.store_mall_directory_rounded,
                            color: const Color(0xFF2563EB),
                            size: 20.sp,
                          ),
                          SizedBox(width: 10.w),
                          Expanded(
                            child: Text(
                              'Pengambilan Mandiri di Kantor Pengelola / BUMDes Desa sesuai jadwal sewa yang dipilih.',
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                color: isDark
                                    ? Colors.white70
                                    : Colors.grey[700],
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    _buildCleanTextField(
                      controller: _addressController,
                      label: 'Alamat Pengantaran / Lokasi Pemasangan',
                      hint: 'Alamat lengkap RT/RW atau nama jalan',
                      prefixIcon: Icons.location_on_outlined,
                      maxLines: 2,
                    ),
                ],
                if (itemType == 'fasilitas' || cat.contains('fasilitas')) ...[
                  SizedBox(height: 12.h),
                  Text(
                    'Kategori Acara',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white60 : Colors.grey[700],
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Sosial (Gratis)',
                              style: TextStyle(fontSize: 12.sp),
                            ),
                          ),
                          selected: _eventCategory == 'sosial',
                          onSelected: (val) =>
                              setState(() => _eventCategory = 'sosial'),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              'Pribadi / Komersil',
                              style: TextStyle(fontSize: 12.sp),
                            ),
                          ),
                          selected: _eventCategory != 'sosial',
                          onSelected: (val) =>
                              setState(() => _eventCategory = 'pribadi'),
                        ),
                      ),
                    ],
                  ),
                ],
                SizedBox(height: 12.h),
                _buildCleanTextField(
                  controller: _notesController,
                  label: _isSewaAlat
                      ? 'Keperluan / Tujuan Penyewaan (Wajib)'
                      : (itemType == 'fasilitas' || cat.contains('fasilitas'))
                          ? 'Tujuan Penggunaan Acara (Opsional)'
                          : 'Catatan Tambahan (Opsional)',
                  hint: _isSewaAlat
                      ? 'Contoh: Acara hajatan keluarga, rapat RT, atau kerja bakti'
                      : (itemType == 'fasilitas' || cat.contains('fasilitas'))
                          ? 'Contoh: Rapat warga, pernikahan, atau turnamen olahraga'
                          : 'Contoh: Titik jemput di depan balai desa',
                  prefixIcon: Icons.edit_note_rounded,
                ),
              ],
            ),
          ),

          SizedBox(height: 18.h),

          // 4. Metode Pembayaran Card (Compact Tile)
          if (total > 0) ...[
            _buildSectionHeader('Metode Pembayaran'),
            SizedBox(height: 8.h),
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(
                  color: isDark
                      ? Colors.white10
                      : Colors.grey.withValues(alpha: 0.15),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(16.r),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16.r),
                  onTap: _showPaymentPicker,
                  child: Padding(
                    padding: EdgeInsets.all(14.w),
                    child: Row(
                      children: [
                        _getSelectedPaymentLeadingWidget(),
                        SizedBox(width: 14.w),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _getSelectedPaymentLabel(),
                                style: TextStyle(
                                  fontSize: 13.5.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                              SizedBox(height: 2.h),
                              Text(
                                'Ketuk untuk memilih metode pembayaran lain',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.grey[500],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10.w,
                            vertical: 5.h,
                          ),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Ubah',
                                style: TextStyle(
                                  fontSize: 11.5.sp,
                                  fontWeight: FontWeight.bold,
                                  color: primaryColor,
                                ),
                              ),
                              SizedBox(width: 4.w),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16.sp,
                                color: primaryColor,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_paymentCategory != 'tunai') ...[
              SizedBox(height: 14.h),
              _buildTransferPaymentSection(isDark, primaryColor),
            ],
            SizedBox(height: 18.h),
          ],

          if (_isSewaAlat) ...[
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(
                  color: _sopAccepted
                      ? primaryColor.withValues(alpha: 0.45)
                      : (isDark
                            ? Colors.white10
                            : Colors.grey.withValues(alpha: 0.2)),
                ),
              ),
              child: CheckboxListTile(
                value: _sopAccepted,
                onChanged: (val) =>
                    setState(() => _sopAccepted = val ?? false),
                activeColor: primaryColor,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12.w,
                  vertical: 4.h,
                ),
                title: Text(
                  'Persetujuan Ketentuan & SOP Penyewaan',
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                subtitle: Text(
                  'Saya bertanggung jawab menjaga kondisi alat selama masa sewa dan mengembalikannya sesuai jadwal.',
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: isDark ? Colors.white60 : Colors.grey[600],
                    height: 1.35,
                  ),
                ),
              ),
            ),
            SizedBox(height: 18.h),
          ],

          // 5. Rincian Pembayaran (Order Summary)
          _buildSectionHeader('Rincian Pembayaran'),
          SizedBox(height: 8.h),
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: isDark
                    ? Colors.white10
                    : Colors.grey.withValues(alpha: 0.15),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                _buildSummaryRow(
                  label: _summaryCostLabel(),
                  value: _currencyFormat.format(total),
                ),
                SizedBox(height: 10.h),
                _buildSummaryRow(
                  label: 'Biaya Layanan & Pemeliharaan',
                  value: 'Gratis',
                  isFree: true,
                ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 10.h),
                  child: Divider(height: 1),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Total Pembayaran',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5.sp,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        _currencyFormat.format(total),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15.sp,
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),

      // Bottom Sticky Action Bar
      bottomSheet: Container(
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          border: Border(
            top: BorderSide(
              color: isDark
                  ? Colors.white10
                  : Colors.grey.withValues(alpha: 0.15),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                flex: 45,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Tagihan',
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: isDark ? Colors.white38 : Colors.grey[500],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _currencyFormat.format(total),
                        style: TextStyle(
                          fontSize: 18.sp,
                          fontWeight: FontWeight.w900,
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 14.w),
              Expanded(
                flex: 55,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitBooking,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(vertical: 14.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          'Sewa Sekarang',
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.bold,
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

  Widget _buildSchedulePicker(bool isDark, Color primaryColor) {
    final mutedColor = isDark ? Colors.white38 : Colors.grey[500];
    final strongColor = isDark ? Colors.white : const Color(0xFF1E293B);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.grey.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: _pickStartDate,
            borderRadius: BorderRadius.circular(12.r),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10.h),
              child: Row(
                children: [
                  Icon(
                    Icons.event_available_rounded,
                    size: 20.sp,
                    color: primaryColor,
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mulai Sewa',
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: mutedColor,
                          ),
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          _formatDate(_startDate),
                          style: TextStyle(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.bold,
                            color: strongColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Ubah',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w800,
                      color: primaryColor,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18.sp,
                    color: primaryColor,
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10.h),
            child: Row(
              children: [
                Icon(
                  Icons.event_busy_rounded,
                  size: 20.sp,
                  color: mutedColor,
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Selesai Sewa',
                        style: TextStyle(fontSize: 11.sp, color: mutedColor),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        _formatDate(_endDate),
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.bold,
                          color: strongColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '$_durationDays Hari',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w800,
                    color: mutedColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      title,
      style: TextStyle(
        fontSize: 14.sp,
        fontWeight: FontWeight.bold,
        color: isDark ? Colors.white70 : const Color(0xFF1E293B),
      ),
    );
  }

  Widget _buildCleanTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    required IconData prefixIcon,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white60 : Colors.grey[700],
          ),
        ),
        SizedBox(height: 6.h),
        Container(
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(
              color: isDark ? Colors.white10 : Colors.grey.shade300,
            ),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            maxLines: maxLines,
            style: TextStyle(
              fontSize: 13.5.sp,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: 12.sp,
                color: isDark ? Colors.white24 : Colors.grey[400],
              ),
              prefixIcon: Icon(prefixIcon, size: 18.sp, color: primaryColor),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 14.w,
                vertical: 12.h,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTransferPaymentSection(bool isDark, Color primaryColor) {
    final String bankName =
        (_paymentCategory == 'ewallet'
                ? (_regionPaymentInfo?['ewallet_name'] ??
                      (_selectedEWallet != null
                          ? _formatEWalletName(_selectedEWallet!)
                          : 'E-Wallet Wilayah'))
                : (_regionPaymentInfo?['bank_name'] ??
                      (_selectedBank != null
                          ? _formatBankName(_selectedBank!)
                          : 'Bank Wilayah')))
            .toString();
    final String accountNumber =
        (_paymentCategory == 'ewallet'
                ? (_regionPaymentInfo?['ewallet_number'] ??
                      _regionPaymentInfo?['account_number'] ??
                      'Hubungi Pengelola BUMDes')
                : (_regionPaymentInfo?['account_number'] ??
                      'Hubungi Pengelola BUMDes'))
            .toString();
    final String accountHolder =
        (_paymentCategory == 'ewallet'
                ? (_regionPaymentInfo?['ewallet_account_name'] ??
                      _regionPaymentInfo?['account_name'] ??
                      'Bendahara BUMDes / Wilayah')
                : (_regionPaymentInfo?['account_name'] ??
                      'Bendahara BUMDes / Wilayah'))
            .toString();

    return Container(
      padding: EdgeInsets.all(15.w),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.account_balance_wallet_rounded,
                color: primaryColor,
                size: 18.sp,
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  'Instruksi Pembayaran Transfer Wilayah',
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          Container(
            padding: EdgeInsets.all(12.w),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(
                color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bankName,
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                  ),
                ),
                SizedBox(height: 4.h),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        accountNumber,
                        style: TextStyle(
                          fontSize: 15.sp,
                          fontWeight: FontWeight.w800,
                          color: primaryColor,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: accountNumber));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Nomor rekening berhasil disalin'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(8.r),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 4.h,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.copy_rounded,
                              size: 14.sp,
                              color: primaryColor,
                            ),
                            SizedBox(width: 4.w),
                            Text(
                              'Salin',
                              style: TextStyle(
                                fontSize: 11.5.sp,
                                fontWeight: FontWeight.bold,
                                color: primaryColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 2.h),
                Text(
                  'a.n. $accountHolder',
                  style: TextStyle(
                    fontSize: 11.5.sp,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 12.h),
          Text(
            'Unggah Bukti Pembayaran (Wajib untuk Transfer)',
            style: TextStyle(
              fontSize: 12.sp,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : const Color(0xFF334155),
            ),
          ),
          SizedBox(height: 8.h),
          if (_paymentProofFile != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12.r),
              child: Stack(
                children: [
                  Image.file(
                    _paymentProofFile!,
                    width: double.infinity,
                    height: 140.h,
                    fit: BoxFit.cover,
                  ),
                  Positioned(
                    top: 8.h,
                    right: 8.w,
                    child: InkWell(
                      onTap: () => setState(() => _paymentProofFile = null),
                      child: Container(
                        padding: EdgeInsets.all(6.w),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 16.sp,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 8.h),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _pickPaymentProof,
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: BorderSide(color: primaryColor.withValues(alpha: 0.45)),
                padding: EdgeInsets.symmetric(vertical: 11.h),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
              ),
              icon: Icon(
                _paymentProofFile != null
                    ? Icons.sync_rounded
                    : Icons.cloud_upload_outlined,
                size: 18.sp,
              ),
              label: Text(
                _paymentProofFile != null
                    ? 'Ganti Foto Bukti Transfer'
                    : 'Pilih / Ambil Foto Bukti Transfer (Maks. 5 MB)',
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow({
    required String label,
    required String value,
    bool isFree = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5.sp,
              color: isDark ? Colors.white54 : Colors.grey[600],
            ),
          ),
        ),
        Flexible(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5.sp,
              fontWeight: FontWeight.bold,
              color: isFree
                  ? Colors.green
                  : (isDark ? Colors.white : const Color(0xFF1E293B)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _waController.dispose();
    _notesController.dispose();
    super.dispose();
  }
}
