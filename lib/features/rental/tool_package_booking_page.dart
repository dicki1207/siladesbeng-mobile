import 'package:siladesbeng_mobile/core/api_config.dart';
import 'package:siladesbeng_mobile/widgets/custom_cached_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:siladesbeng_mobile/features/rental/rental_booking_page.dart';
import 'package:siladesbeng_mobile/features/common/unit_service_chat_page.dart';
import 'package:siladesbeng_mobile/services/rental_service.dart';
import 'package:siladesbeng_mobile/core/verification_guard.dart';

class ToolPackageBookingPage extends StatefulWidget {
  const ToolPackageBookingPage({super.key});

  @override
  State<ToolPackageBookingPage> createState() => _ToolPackageBookingPageState();
}

class _ToolPackageBookingPageState extends State<ToolPackageBookingPage>
    with SingleTickerProviderStateMixin {
  late final ShowcaseView _showcaseView;

  // Showcase Tour Keys
  final GlobalKey _keyTabs = GlobalKey();
  final GlobalKey _keyItem = GlobalKey();
  final GlobalKey _keyBottomBar = GlobalKey();

  late TabController _tabController;
  final int _durationDays = 1;
  final RentalService _rentalService = RentalService();

  // State for Tab 1: Paket Admin Desa
  int? _selectedPackageIndex;
  List<Map<String, dynamic>> _adminPackages = [];

  // State for Tab 2: Rangkai Paket Sendiri (Harga Satuan)
  List<Map<String, dynamic>> _customItems = [];
  bool _isLoading = true;

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  int _parseInt(dynamic val, [int defaultValue = 0]) {
    if (val == null) return defaultValue;
    if (val is int) return val;
    if (val is double) return val.toInt();
    if (val is num) return val.toInt();
    if (val is String) {
      return int.tryParse(val) ??
          (double.tryParse(val)?.toInt() ?? defaultValue);
    }
    return defaultValue;
  }

  String _tariffSuffix(dynamic billingBasis) {
    return billingBasis?.toString() == 'per_activity' ? '/ Kegiatan' : '/ Hari';
  }

  @override
  void initState() {
    super.initState();
    _showcaseView = ShowcaseView.register();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    _fetchItems();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndStartShowcase(
);
    });
  }

  Future<void> _checkAndStartShowcase(
) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasSeenTour = prefs.getBool('has_seen_tool_rental_tour') ?? false;
      if (!hasSeenTour && mounted) {
        await Future.delayed(const Duration(milliseconds: 700));
        if (mounted) {
          _showcaseView.startShowCase([
            _keyTabs,
            _keyItem,
            _keyBottomBar,
          ]);
          await prefs.setBool('has_seen_tool_rental_tour', true);
        }
      }
    } catch (e) {
      debugPrint('Tool rental showcase error: $e');
    }
  }



  @override
  void dispose() {
    // _showcaseView.unregister(); // Prevent unregister on route replace race condition
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchItems() async {
    try {
      final items = await _rentalService.getRentalItems();
      if (mounted) {
        setState(() {
          _adminPackages = items
              .where(
                (item) => item['unit'] == 'Paket' || item['unit'] == 'paket',
              )
              .map((item) {
                final int itemPrice = _parseInt(
                  item['price'] ?? item['harga'] ?? item['harga_satuan'],
                );
                return {
                  'id': _parseInt(item['id']),
                  'name': item['name'] ?? item['nama'] ?? 'Paket Alat',
                  'items':
                      item['description'] ??
                      item['deskripsi'] ??
                      'Perlengkapan alat terpadu dari BUMDes',
                  'price': itemPrice,
                  'description':
                      item['description'] ??
                      item['deskripsi'] ??
                      'Penyewaan perlengkapan berkualitas, kokoh, dan terawat dari BUMDes.',
                  'image': item['image'] ?? item['foto'],
                  'billing_basis':
                      item['billing_basis']?.toString() ?? 'per_day',
                  'payment_info': item['payment_info'],
                  'details':
                      (item['description'] != null &&
                          item['description'].toString().isNotEmpty)
                      ? [item['description'].toString()]
                      : [
                          'Peralatan lengkap dan siap pakai',
                          'Layanan pengantaran tersedia',
                        ],
                };
              })
              .toList();

          _customItems = items
              .where(
                (item) => item['unit'] != 'Paket' && item['unit'] != 'paket',
              )
              .map((item) {
                final int itemPrice = _parseInt(
                  item['price'] ?? item['harga'] ?? item['harga_satuan'],
                );
                return {
                  'id': _parseInt(item['id']),
                  'name': item['name'] ?? item['nama'] ?? 'Alat',
                  'price': itemPrice,
                  'qty': 1,
                  'unit': item['unit'] ?? 'unit',
                  'selected': false,
                  'image': item['image'] ?? item['foto'],
                  'billing_basis':
                      item['billing_basis']?.toString() ?? 'per_day',
                  'payment_info': item['payment_info'],
                  'icon': Icons.handyman_outlined,
                  'description': item['description'] ?? item['deskripsi'] ?? '',
                };
              })
              .toList();

          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showDetailModal(
    BuildContext context,
    Map<String, dynamic> item, {
    int? adminIndex,
    int? customIndex,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final int itemPrice = _parseInt(item['price']);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: Theme.of(ctx).scaffoldBackgroundColor,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        padding: EdgeInsets.only(
          top: 16.h,
          left: 20.w,
          right: 20.w,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              SizedBox(height: 18.h),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14.r),
                      child:
                          (item['image'] != null &&
                              item['image'].toString().isNotEmpty)
                          ? CustomCachedImage(
                              item['image'],
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Icon(
                                    adminIndex != null
                                        ? Icons.inventory_2_outlined
                                        : Icons.handyman_outlined,
                                    color: primaryColor,
                                    size: 26.sp,
                                  ),
                            )
                          : Icon(
                              adminIndex != null
                                  ? Icons.inventory_2_outlined
                                  : Icons.handyman_outlined,
                              color: primaryColor,
                              size: 26.sp,
                            ),
                    ),
                  ),
                  SizedBox(width: 14.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['name'] ?? 'Detail Paket',
                          style: TextStyle(
                            fontSize: 17.sp,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                        ),
                        SizedBox(height: 3.h),
                        Text(
                          '${_currencyFormat.format(itemPrice)} ${_tariffSuffix(item['billing_basis'])}',
                          style: TextStyle(
                            fontSize: 14.5.sp,
                            fontWeight: FontWeight.w900,
                            color: primaryColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 20.h),
              Text(
                'Deskripsi Layanan',
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
              SizedBox(height: 6.h),
              Text(
                item['description'] ??
                    'Penyewaan perlengkapan berkualitas, kokoh, dan terawat dari BUMDes.',
                style: TextStyle(
                  fontSize: 13.sp,
                  color: isDark ? Colors.white60 : Colors.grey[700],
                  height: 1.5,
                ),
              ),
              if (item['details'] != null &&
                  (item['details'] as List).isNotEmpty) ...[
                SizedBox(height: 16.h),
                Text(
                  'Fasilitas & Kelengkapan:',
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                SizedBox(height: 8.h),
                ...((item['details'] as List<dynamic>?) ?? [])
                    .map((e) => e.toString())
                    .map(
                      (detail) => Padding(
                        padding: EdgeInsets.only(bottom: 6.h),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              color: primaryColor,
                              size: 16.sp,
                            ),
                            SizedBox(width: 8.w),
                            Expanded(
                              child: Text(
                                detail,
                                style: TextStyle(
                                  fontSize: 12.5.sp,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.grey[800],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
              SizedBox(height: 24.h),
              Row(
                children: [
                  Container(
                    height: 48.h,
                    width: 48.h,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: isDark
                            ? Colors.white24
                            : primaryColor.withValues(alpha: 0.3),
                      ),
                      borderRadius: BorderRadius.circular(14.r),
                    ),
                    child: IconButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => UnitServiceChatPage(
                              serviceType: 'penyewaan',
                              title: 'Layanan Pesan Penyewaan Alat',
                              itemInquiry: item['name'] ?? 'Paket Alat',
                              itemImage: item['image'],
                              itemPrice: itemPrice.toString(),
                              itemUnit: _tariffSuffix(item['billing_basis'])
                                  .toLowerCase(),
                            ),
                          ),
                        );
                      },
                      icon: Icon(
                        Icons.chat_bubble_outline_rounded,
                        color: primaryColor,
                        size: 20.sp,
                      ),
                      tooltip: 'Tanya Petugas',
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        if (adminIndex != null) {
                          setState(() {
                            _tabController.index = 0;
                            _selectedPackageIndex = adminIndex;
                          });
                          _handleBooking();
                        } else if (customIndex != null) {
                          setState(() {
                            _tabController.index = 1;
                            _customItems[customIndex]['selected'] = true;
                            if (_parseInt(_customItems[customIndex]['qty']) == 0) {
                              _customItems[customIndex]['qty'] = 1;
                            }
                          });
                          _handleBooking();
                        }
                      },
                      icon: Icon(Icons.shopping_bag_outlined, size: 18.sp),
                      label: Text(
                        'Pilih & Sewa Paket Ini',
                        style: TextStyle(
                            fontSize: 14.sp, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 14.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _calculateCustomDailyPrice() {
    int total = 0;
    for (var item in _customItems) {
      if (item['selected'] == true) {
        total += _parseInt(item['price']) * _parseInt(item['qty'], 1);
      }
    }
    return total;
  }

  int _getTotalPrice() {
    if (_tabController.index == 0) {
      if (_selectedPackageIndex == null ||
          _adminPackages.isEmpty ||
          _selectedPackageIndex! >= _adminPackages.length) {
        return 0;
      }
      return _parseInt(_adminPackages[_selectedPackageIndex!]['price']) *
          _durationDays;
    } else {
      return _calculateCustomDailyPrice() * _durationDays;
    }
  }

  String _getSummaryTitle() {
    if (_tabController.index == 0 &&
        _selectedPackageIndex != null &&
        _selectedPackageIndex! < _adminPackages.length) {
      return _adminPackages[_selectedPackageIndex!]['name'];
    } else {
      List<String> items = [];
      for (var item in _customItems) {
        if (item['selected'] == true && _parseInt(item['qty']) > 0) {
          items.add('${item['qty']} ${item['unit']} (${item['name']})');
        }
      }
      return items.isEmpty
          ? 'Belum Pilih Alat'
          : 'Paket Custom: ${items.join(', ')}';
    }
  }

  Future<void> _handleBooking() async {
    final canProceed = await VerificationGuard.ensureVerified(
      context,
      serviceName: 'layanan penyewaan alat',
    );
    if (!canProceed || !mounted) return;

    final int total = _getTotalPrice();
    if (total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih paket atau item alat terlebih dahulu!'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final String packageName = _tabController.index == 0
        ? _getSummaryTitle()
        : 'Paket Custom Bebas';

    final String itemsDesc =
        _tabController.index == 0 &&
            _selectedPackageIndex != null &&
            _selectedPackageIndex! < _adminPackages.length
        ? _adminPackages[_selectedPackageIndex!]['items']
        : _getSummaryTitle();

    final int pricePerDay = _tabController.index == 0
        ? (_selectedPackageIndex != null &&
                  _selectedPackageIndex! < _adminPackages.length
              ? _parseInt(_adminPackages[_selectedPackageIndex!]['price'])
              : 0)
        : _calculateCustomDailyPrice();

    final List<Map<String, dynamic>> packageItems = [];
    Map<String, dynamic>? paymentInfo;
    String billingBasis = 'per_day';
    if (_tabController.index == 0 &&
        _selectedPackageIndex != null &&
        _selectedPackageIndex! < _adminPackages.length) {
      final selectedPkg = _adminPackages[_selectedPackageIndex!];
      final int pkgId = _parseInt(selectedPkg['id']);
      billingBasis = selectedPkg['billing_basis']?.toString() ?? 'per_day';
      if (pkgId > 0) {
        packageItems.add({
          'barang_id': pkgId,
          'quantity': 1,
          'price': _parseInt(selectedPkg['price']),
          'billing_basis': billingBasis,
        });
      }
      if (selectedPkg['payment_info'] is Map) {
        paymentInfo = Map<String, dynamic>.from(
          selectedPkg['payment_info'] as Map,
        );
      }
    } else {
      for (final item in _customItems) {
        if (item['selected'] == true && _parseInt(item['qty']) > 0) {
          final String itemBasis =
              item['billing_basis']?.toString() ?? 'per_day';
          packageItems.add({
            'barang_id': _parseInt(item['id']),
            'quantity': _parseInt(item['qty']),
            'price': _parseInt(item['price']),
            'billing_basis': itemBasis,
          });
          if (paymentInfo == null && item['payment_info'] is Map) {
            paymentInfo = Map<String, dynamic>.from(
              item['payment_info'] as Map,
            );
          }
        }
      }
      if (packageItems.isNotEmpty) {
        final bool allPerActivity = packageItems.every(
          (e) => e['billing_basis']?.toString() == 'per_activity',
        );
        billingBasis = allPerActivity ? 'per_activity' : 'per_day';
      }
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RentalBookingPage(
          item: {
            'id': packageItems.isNotEmpty
                ? packageItems.first['barang_id']
                : 0,
            'name': packageName,
            'price': pricePerDay,
            'billing_basis': billingBasis,
            'type': 'paket',
            'is_package': packageItems.length > 1,
            'package_items': packageItems,
            'payment_info': paymentInfo,
            'description': itemsDesc,
            'image': '${ApiConfig.baseUrl}/assets/img/package_placeholder.png',
          },
          category: 'Paket Sewa Alat',
          initialDuration: _durationDays,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Penyewaan Alat',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 18.sp,
            letterSpacing: 0.3,
          ),
        ),
        backgroundColor: const Color(0xFF2563EB),
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Showcase(
            titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
            descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
            key: _keyTabs,
            title: 'Pilihan Mode Sewa',
            description: 'Pilih "Paket Alat Desa" untuk paket lengkap hemat, atau "Buat Paket Sendiri" untuk memilih alat satuan sesuai kebutuhan.',
            targetBorderRadius: BorderRadius.circular(25.r),
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              padding: EdgeInsets.all(4.w),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(25.r),
              ),
              child: TabBar(
              controller: _tabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelPadding: EdgeInsets.symmetric(horizontal: 4.w),
              indicator: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(22.r),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              labelColor: isDark ? Colors.white : primaryColor,
              unselectedLabelColor: Colors.white.withValues(alpha: 0.85),
              labelStyle: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.5.sp,
              ),
              unselectedLabelStyle: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12.5.sp,
              ),
              tabs: [
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory_2_rounded, size: 15.sp),
                        SizedBox(width: 5.w),
                        const Text('Paket Alat Desa'),
                      ],
                    ),
                  ),
                ),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.handyman_rounded, size: 15.sp),
                        SizedBox(width: 5.w),
                        const Text('Buat Paket Sendiri'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          ),
        ),
      ),
      body: Column(
        children: [
          const VerificationBanner(),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const BouncingScrollPhysics(),
              children: [_buildAdminPackagesTab(), _buildCustomPackageTab()],
            ),
          ),
          _buildBottomBar(),
        ],
      ),
    );
  }

  Widget _buildAdminPackagesTab() {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: Theme.of(context).primaryColor),
      );
    }
    if (_adminPackages.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 60.sp, color: Colors.grey[400]),
            SizedBox(height: 12.h),
            Text(
              'Belum ada paket alat tersedia.',
              style: TextStyle(fontSize: 15.sp, color: Colors.grey),
            ),
          ],
        ),
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.all(16.w),
      itemCount: _adminPackages.length,
      itemBuilder: (context, idx) {
        final item = _adminPackages[idx];
        final isSelected = _selectedPackageIndex == idx;
        final int itemPrice = _parseInt(item['price']);

        final cardWidget = GestureDetector(
          onTap: () {
            setState(() => _selectedPackageIndex = idx);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: EdgeInsets.only(bottom: 14.h),
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: isSelected
                  ? primaryColor.withValues(alpha: 0.08)
                  : Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: isSelected
                    ? primaryColor
                    : (isDark
                          ? Colors.white10
                          : Colors.grey.withValues(alpha: 0.15)),
                width: isSelected ? 1.5 : 1,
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        item['name']?.toString() ?? 'Paket Alat',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.5.sp,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1E293B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(width: 8.w),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8.w,
                        vertical: 3.h,
                      ),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Text(
                        'Paket Resmi',
                        style: TextStyle(
                          color: primaryColor,
                          fontSize: 10.5.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 6.h),
                Text(
                  item['items']?.toString() ?? '',
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.grey[600],
                    fontSize: 12.5.sp,
                    height: 1.35,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: 14.h),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tarif Sewa',
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: isDark ? Colors.white38 : Colors.grey[500],
                            ),
                          ),
                          SizedBox(height: 2.h),
                          Text(
                            '${_currencyFormat.format(itemPrice)} ${_tariffSuffix(item['billing_basis'])}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: primaryColor,
                              fontSize: 15.sp,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isSelected ? primaryColor : Colors.grey[400],
                      size: 22.sp,
                    ),
                  ],
                ),
                SizedBox(height: 14.h),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _showDetailModal(context, item, adminIndex: idx),
                        icon: Icon(Icons.info_outline_rounded, size: 16.sp),
                        label: Text(
                          'Lihat Detail',
                          style: TextStyle(
                            fontSize: 12.5.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryColor,
                          side: BorderSide(color: primaryColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          padding: EdgeInsets.symmetric(vertical: 10.h),
                        ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() => _selectedPackageIndex = idx);
                          _handleBooking();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r),
                          ),
                          padding: EdgeInsets.symmetric(vertical: 10.h),
                          elevation: 0,
                        ),
                        child: Text(
                          'Langsung Sewa',
                          style: TextStyle(
                            fontSize: 12.5.sp,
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

        if (idx == 0) {
          return Showcase(
            titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
            descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
            key: _keyItem,
            title: 'Pilih Paket Sewa',
            description: 'Ketuk pada kartu paket untuk memilih paket perlengkapan yang ingin disewa.',
            targetBorderRadius: BorderRadius.circular(16.r),
            child: cardWidget,
          );
        }

        return cardWidget;
      },
    );
  }

  Widget _buildCustomPackageTab() {
    if (_isLoading) {
      return Center(
        child: CircularProgressIndicator(color: Theme.of(context).primaryColor),
      );
    }
    if (_customItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.handyman_outlined, size: 60.sp, color: Colors.grey[400]),
            SizedBox(height: 12.h),
            Text(
              'Tidak ada alat satuan tersedia saat ini.',
              style: TextStyle(fontSize: 15.sp, color: Colors.grey),
            ),
          ],
        ),
      );
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Padding(
      padding: EdgeInsets.all(16.w),
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              margin: EdgeInsets.only(bottom: 14.h),
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(color: primaryColor.withValues(alpha: 0.15)),
              ),
              child: Row(
                children: [
                  Icon(Icons.touch_app_rounded, color: primaryColor, size: 20.sp),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Text(
                      'Pilih alat yang Anda butuhkan dan sesuaikan jumlahnya untuk membuat paket sendiri.',
                      style: TextStyle(
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF334155),
                        fontSize: 12.sp,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.65,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, idx) => _buildCustomItemCard(idx),
              childCount: _customItems.length,
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: 20.h)),
        ],
      ),
    );
  }

  Widget _buildCustomItemCard(int idx) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final item = _customItems[idx];
    final bool isSelected = item['selected'] == true;
    final int qty = _parseInt(item['qty'], 1);
    final int price = _parseInt(item['price']);

    return GestureDetector(
      onTap: () {
        setState(() {
          _customItems[idx]['selected'] = !isSelected;
          if (_customItems[idx]['selected'] == true && qty == 0) {
            _customItems[idx]['qty'] = 1;
          }
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isSelected
              ? primaryColor.withValues(alpha: 0.08)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(
            color: isSelected
                ? primaryColor
                : (isDark
                      ? Colors.white10
                      : Colors.grey.withValues(alpha: 0.15)),
            width: isSelected ? 1.5 : 1,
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
            // Top Thumbnail Box
            Expanded(
              flex: 50,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(15.r),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(15.r),
                      ),
                      child:
                          (item['image'] != null &&
                              item['image'].toString().isNotEmpty)
                          ? CustomCachedImage(
                              item['image'].toString(),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.handyman_outlined,
                                size: 36.sp,
                                color: Colors.grey[400],
                              ),
                            )
                          : Icon(
                              Icons.handyman_outlined,
                              size: 36.sp,
                              color: Colors.grey[400],
                            ),
                    ),
                  ),
                  Positioned(
                    top: 8.h,
                    right: 8.w,
                    child: Container(
                      padding: EdgeInsets.all(4.w),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? primaryColor
                            : Colors.white.withValues(alpha: 0.8),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isSelected ? Icons.check_rounded : Icons.add_rounded,
                        size: 14.sp,
                        color: isSelected ? Colors.white : Colors.grey[700],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Bottom Info Box
            Expanded(
              flex: 50,
              child: Padding(
                padding: EdgeInsets.all(10.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['name']?.toString() ?? 'Alat',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.sp,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 2.h),
                        Text(
                          '${_currencyFormat.format(price)} ${_tariffSuffix(item['billing_basis'])}',
                          style: TextStyle(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.bold,
                            color: primaryColor,
                          ),
                        ),
                      ],
                    ),
                    // Quantity Control
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        InkWell(
                          onTap: () {
                            if (qty > 1) {
                              setState(
                                () => _customItems[idx]['qty'] = qty - 1,
                              );
                            } else if (qty == 1) {
                              setState(() {
                                _customItems[idx]['selected'] = false;
                                _customItems[idx]['qty'] = 0;
                              });
                            }
                          },
                          child: Container(
                            padding: EdgeInsets.all(4.w),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white12
                                  : Colors.grey.shade200,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.remove, size: 14.sp),
                          ),
                        ),
                        Text(
                          '$qty',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.sp,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            setState(() {
                              _customItems[idx]['selected'] = true;
                              _customItems[idx]['qty'] = qty + 1;
                            });
                          },
                          child: Container(
                            padding: EdgeInsets.all(4.w),
                            decoration: BoxDecoration(
                              color: primaryColor,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.add,
                              size: 14.sp,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }


  Widget _buildBottomBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final int total = _getTotalPrice();

    return Showcase(
      titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
      descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
      key: _keyBottomBar,
      title: 'Total & Lanjutkan Pemesanan',
      description: 'Periksa estimasi biaya sewa harian dan ketuk tombol "Lanjutkan Sewa" untuk melengkapi formulir jadwal dan pengantaran.',
      targetBorderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      child: Container(
        padding: EdgeInsets.only(
          left: 20.w,
          right: 20.w,
          top: 16.h,
          bottom: MediaQuery.of(context).padding.bottom + 16,
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
              blurRadius: 15,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row: Total Price & Checkout Button
              Row(
                children: [
                  Expanded(
                    flex: 48,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Estimasi Total Biaya',
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white38 : Colors.grey[500],
                          ),
                        ),
                        SizedBox(height: 2.h),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _currencyFormat.format(total),
                            style: TextStyle(
                              fontSize: 18.5.sp,
                              fontWeight: FontWeight.w900,
                              color: primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    flex: 52,
                    child: ElevatedButton.icon(
                      onPressed: _handleBooking,
                      icon: Icon(Icons.arrow_forward_rounded, size: 16.sp),
                      label: Text(
                        'Lanjutkan Sewa',
                        style: TextStyle(
                          fontSize: 13.5.sp,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.symmetric(vertical: 13.h),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
