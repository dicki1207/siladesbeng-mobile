import 'package:flutter/material.dart';
import 'package:siladesbeng_mobile/core/verification_guard.dart';
import 'package:siladesbeng_mobile/widgets/custom_cached_image.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';
import 'rental_booking_page.dart';
import 'item_detail_page.dart';
import 'package:siladesbeng_mobile/services/rental_service.dart';

class FacilityRentalPage extends StatefulWidget {
  final int initialTabIndex;
  const FacilityRentalPage({super.key, this.initialTabIndex = 0});

  @override
  State<FacilityRentalPage> createState() => _FacilityRentalPageState();
}

class _FacilityRentalPageState extends State<FacilityRentalPage>
    with SingleTickerProviderStateMixin {
  late final ShowcaseView _showcaseView;
  final GlobalKey _keyFacilityTabs = GlobalKey();
  final GlobalKey _keyFacilityItem = GlobalKey();

  late TabController _tabController;
  List<dynamic> _vehicles = [];
  List<dynamic> _buildings = [];
  bool _isLoading = true;
  final RentalService _rentalService = RentalService();

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  @override
  void initState() {
    super.initState();
    _showcaseView = ShowcaseView.register();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex,
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    _fetchFacilities();
  }

  @override
  void dispose() {
    // _showcaseView.unregister(); // Prevent unregister on route replace race condition
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _checkAndStartShowcase(
) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasSeenTour = prefs.getBool('has_seen_facility_tour') ?? false;
      if (!hasSeenTour && mounted) {
        await Future.delayed(const Duration(milliseconds: 700));
        if (mounted) {
          _showcaseView.startShowCase([_keyFacilityTabs, _keyFacilityItem]);
          await prefs.setBool('has_seen_facility_tour', true);
        }
      }
    } catch (e) {
      debugPrint('Facility showcase error: $e');
    }
  }



  Future<void> _fetchFacilities() async {
    setState(() => _isLoading = true);

    try {
      final fasilitasData = await _rentalService.getFasilitasItems();
      final mobilData = await _rentalService.getMobilItems();

      if (!mounted) return;

      bool isRetiredAmbulance(dynamic item) {
        if (item is! Map) return false;
        final name = (item['name'] ?? '').toString().toLowerCase();
        final category = (item['category'] ?? '').toString().toLowerCase();
        return item['is_ambulance'] == true ||
            name.contains('ambulan') ||
            category.contains('ambulan');
      }

      // Extract public facility vehicles from Mobil data (excluding retired ambulance)
      final publicVehiclesFromMobil = mobilData.where((item) {
        if (item is! Map || isRetiredAmbulance(item)) return false;
        final name = (item['name'] ?? '').toString().toLowerCase();
        final category = (item['category'] ?? '').toString().toLowerCase();
        return name.contains('bus') ||
            name.contains('operasional') ||
            category.contains('fasilitas');
      }).toList();

      final List<dynamic> combinedData = [
        ...fasilitasData.where((item) => !isRetiredAmbulance(item)),
        ...publicVehiclesFromMobil,
      ];

      if (combinedData.isNotEmpty) {
        final vehicles = combinedData
            .where(
              (i) =>
                  (i is Map &&
                  (i['is_vehicle'] == true ||
                      i['type'] == 'mobil' ||
                      (i['name'] ?? '').toString().toLowerCase().contains(
                        'mobil',
                      ) ||
                      (i['name'] ?? '').toString().toLowerCase().contains(
                        'bus',
                      ))),
            )
            .toList();

        final buildings = combinedData
            .where(
              (i) =>
                  !vehicles.contains(i) &&
                  (i['type'] == 'fasilitas' || i['type'] == null),
            )
            .toList();

        setState(() {
          _vehicles = vehicles;
          _buildings = buildings;
          _isLoading = false;
        });
      } else {
        setState(() {
          _vehicles = [];
          _buildings = [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _vehicles = [];
        _buildings = [];
        _isLoading = false;
      });
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkAndStartShowcase(
);
      });
    }
  }

  void _showStandardBookingModal(Map<String, dynamic> item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ItemDetailPage(
          item: item,
          category: 'Fasilitas Umum',
          bookingPage: RentalBookingPage(
            item: item,
            category: 'Fasilitas Umum',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          'Fasilitas Umum',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.3,
          ),
        ),
        backgroundColor: const Color(0xFF2563EB),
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
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Showcase(
            titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
            descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
            key: _keyFacilityTabs,
            title: 'Kategori Fasilitas Desa',
            description: 'Pilih tab "Kendaraan Desa" untuk transportasi kegiatan warga, atau "Gedung & Lapangan" untuk tempat acara warga.',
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
                          Icon(Icons.airport_shuttle_rounded, size: 15.sp),
                          SizedBox(width: 5.w),
                          const Text('Kendaraan Desa'),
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
                          Icon(Icons.domain_rounded, size: 15.sp),
                          SizedBox(width: 5.w),
                          const Text('Gedung & Lapangan'),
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
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: primaryColor))
                : TabBarView(
                    controller: _tabController,
                    physics: const BouncingScrollPhysics(),
                    children: [
                      _buildFacilityList(_vehicles, isVehicleTab: true),
                      _buildFacilityList(_buildings, isVehicleTab: false),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFacilityList(List<dynamic> items, {required bool isVehicleTab}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchFacilities,
        color: primaryColor,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.2),
            Center(
              child: Column(
                children: [
                  Icon(
                    isVehicleTab
                        ? Icons.airport_shuttle_outlined
                        : Icons.domain_disabled_rounded,
                    size: 60.sp,
                    color: Colors.grey[400],
                  ),
                  SizedBox(height: 12.h),
                  Text(
                    isVehicleTab
                        ? 'Belum ada kendaraan operasional terdaftar.'
                        : 'Belum ada fasilitas gedung atau lapangan terdaftar.',
                    style: TextStyle(fontSize: 14.sp, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchFacilities,
      color: primaryColor,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          // 1. Info Banner
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 14.w,
                  vertical: 10.h,
                ),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14.r),
                  border: Border.all(
                    color: primaryColor.withValues(alpha: 0.15),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isVehicleTab
                          ? Icons.directions_bus_rounded
                          : Icons.info_outline_rounded,
                      color: primaryColor,
                      size: 18.sp,
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(
                        isVehicleTab
                            ? 'Peminjaman bus desa dan kendaraan operasional untuk kegiatan masyarakat.'
                            : 'Peminjaman balai pertemuan warga, aula serbaguna, dan sarana olahraga desa.',
                        style: TextStyle(
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF334155),
                          fontSize: 11.5.sp,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 2. Daftar Grid Item
          SliverPadding(
            padding: EdgeInsets.all(16.w),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12.0,
                mainAxisSpacing: 12.0,
                childAspectRatio: 0.65,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildFacilityCard(items[index], index),
                childCount: items.length,
              ),
            ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: 30.h)),
        ],
      ),
    );
  }

  Widget _buildFacilityCard(dynamic item, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    final String itemName = item['name']?.toString() ?? 'Fasilitas Desa';
    final bool isVehicle =
        item['is_vehicle'] == true ||
        item['type'] == 'mobil' ||
        itemName.toLowerCase().contains('bus') ||
        itemName.toLowerCase().contains('mobil');

    double priceVal = 0;
    if (item['price'] != null) {
      if (item['price'] is String) {
        priceVal = double.tryParse(item['price'].toString()) ?? 0;
      } else if (item['price'] is num) {
        priceVal = (item['price'] as num).toDouble();
      }
    }

    final String rawImageUrl = item['image']?.toString() ?? '';
    final bool hasValidNetworkImage =
        rawImageUrl.isNotEmpty &&
        rawImageUrl.startsWith('http') &&
        !rawImageUrl.contains('placeholder') &&
        !rawImageUrl.contains('fasilitas.png');

    const String status = 'Tersedia';
    const Color statusColor = Color(0xFF10B981);

    final cardWidget = GestureDetector(
      onTap: () {
        _showStandardBookingModal(item as Map<String, dynamic>);
      },
      child: Container(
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
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(15.r),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(15.r),
                      ),
                      child: hasValidNetworkImage
                          ? CustomCachedImage(
                              rawImageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  _buildFallbackIcon(isVehicle, primaryColor),
                            )
                          : _buildFallbackIcon(isVehicle, primaryColor),
                    ),
                  ),
                  // Status Badge
                  Positioned(
                    top: 8.h,
                    right: 8.w,
                    child: Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 7.w,
                        vertical: 3.h,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor,
                        borderRadius: BorderRadius.circular(10.r),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 10.sp,
                          ),
                          SizedBox(width: 3.w),
                          Text(
                            status.toUpperCase(),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8.5.sp,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom Content Box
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
                        // Category Tag
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(6.r),
                          ),
                          child: Text(
                            item['type_badge']?.toString() ??
                                (isVehicle ? 'Kendaraan' : 'Fasilitas'),
                            style: TextStyle(
                              color: primaryColor,
                              fontSize: 9.5.sp,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          itemName,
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
                          priceVal == 0
                              ? 'Gratis (Layanan Warga)'
                              : '${_currencyFormat.format(priceVal.toInt())} / Hari',
                          style: TextStyle(
                            fontSize: 11.5.sp,
                            fontWeight: FontWeight.bold,
                            color: priceVal == 0
                                ? const Color(0xFF10B981)
                                : primaryColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),

                    // Action Pill Button
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(vertical: 6.h),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Ajukan Pinjam',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                          SizedBox(width: 4.w),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13.sp,
                            color: primaryColor,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (index == 0) {
      return Showcase(
        titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
        descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
        key: _keyFacilityItem,
        title: 'Pilih Fasilitas Desa',
        description: 'Ketuk untuk melihat informasi fasilitas desa atau langsung ajukan peminjaman untuk kegiatan warga.',
        targetBorderRadius: BorderRadius.circular(16.r),
        child: cardWidget,
      );
    }

    return cardWidget;
  }

  Widget _buildFallbackIcon(bool isVehicle, Color primaryColor) {
    return Center(
      child: Container(
        padding: EdgeInsets.all(12.w),
        decoration: BoxDecoration(
          color: primaryColor.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(
          isVehicle ? Icons.airport_shuttle_rounded : Icons.domain_rounded,
          size: 32.sp,
          color: primaryColor,
        ),
      ),
    );
  }
}
