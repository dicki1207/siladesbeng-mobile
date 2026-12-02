import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:intl/intl.dart';
import 'package:siladesbeng_mobile/utils/custom_cache_manager.dart';
import 'package:siladesbeng_mobile/features/auth/login_page.dart'; // Import Full Screen Login Page
import 'package:siladesbeng_mobile/features/notification/notification_page.dart';
import 'package:siladesbeng_mobile/features/rental/tool_package_booking_page.dart';
import 'package:siladesbeng_mobile/features/gas/gas_page.dart';
import 'package:siladesbeng_mobile/features/rental/facility_rental_page.dart';
import 'package:siladesbeng_mobile/features/rental/car_rental_page.dart';
import 'package:siladesbeng_mobile/features/news/news_detail_page.dart';
import 'package:siladesbeng_mobile/features/home/search_page.dart';
import 'package:siladesbeng_mobile/features/assistant/assistant_page.dart';
import 'package:siladesbeng_mobile/widgets/premium_header.dart';
import 'package:siladesbeng_mobile/core/api_config.dart';
import 'package:siladesbeng_mobile/features/home/all_services_page.dart';

class HomePage extends StatefulWidget {
  final VoidCallback onNavigateToProfile;
  final VoidCallback onNavigateToNews;

  const HomePage({
    super.key,
    required this.onNavigateToProfile,
    required this.onNavigateToNews,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final ShowcaseView _showcaseView;

  // Showcase Tour Keys
  final GlobalKey _keyNotif = GlobalKey();
  final GlobalKey _keySearch = GlobalKey();
  final GlobalKey _keyUnitPelayanan = GlobalKey();
  final GlobalKey _keyAsisten = GlobalKey();

  List<dynamic> _banners = [];
  // URL banner yang gambarnya gagal dimuat -> slide-nya dibuang dari carousel
  final Set<String> _failedBannerUrls = {};
  int _currentBannerIndex = 0;
  List<dynamic> _announcements = [];
  List<dynamic> _unitPelayanan = [];
  bool _isUnitPelayananExpanded = false;
  List<dynamic> _availableServices = [];
  List<Map<String, dynamic>> _popularItems = [];
  String _selectedRekomendasiCategory = 'Semua';
  // _isLoading removed — fallback data renders instantly
  final ValueNotifier<Offset> _assistantPos = ValueNotifier(const Offset(-1, -1));
  final TextEditingController _searchController = TextEditingController();

  String _userName = 'Tamu';
  String? _userImagePath;
  String? _userImageUrl;
  bool _isLoggedIn = false;
  int _unreadNotificationCount = 0;

  @override
  void initState() {
    super.initState();
    _showcaseView = ShowcaseView.register(scope: 'home');
    _unitPelayanan = _getDefaultUnitPelayanan();
    _popularItems = [];
    _announcements = [];
    _loadProfileData();
    _fetchPublicData();
    _fetchUnreadNotifications();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndStartShowcase(
);
    });
  }

  Future<void> _checkAndStartShowcase(
) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasSeenTour = prefs.getBool('has_seen_home_tour') ?? false;
      if (!hasSeenTour && mounted) {
        await Future.delayed(const Duration(milliseconds: 700));
        if (mounted) {
          _showcaseView.startShowCase([
            _keySearch,
            _keyNotif,
            _keyUnitPelayanan,
            _keyAsisten,
          ]);
          await prefs.setBool('has_seen_home_tour', true);
        }
      }
    } catch (e) {
      debugPrint('Home showcase error: $e');
    }
  }


  Future<void> _loadProfileData() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');
    final isLoggedIn = token != null;
    final name = isLoggedIn
        ? (prefs.getString('profile_name') ?? 'Pengguna')
        : 'Tamu';
    final imagePath = prefs.getString('profile_image');
    final imageUrl = prefs.getString('profile_image_url');
    if (mounted) {
      setState(() {
        _isLoggedIn = isLoggedIn;
        _userName = name;
        _userImagePath = imagePath;
        _userImageUrl = imageUrl;
      });
    }
  }

  Future<void> _fetchUnreadNotifications() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token') ?? prefs.getString('auth_token');
      if (token == null) {
        if (mounted) setState(() => _unreadNotificationCount = 0);
        return;
      }

      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/notifications'),
        headers: {
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['data'] != null) {
          final count = data['data']['unreadCount'] ?? 0;
          if (mounted) {
            setState(() {
              _unreadNotificationCount = int.tryParse(count.toString()) ?? 0;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching unread notifications: $e');
    }
  }

  List<Map<String, String>> _getDefaultUnitPelayanan() {
    return [
      {
        'action': 'Sewa Transportasi',
        'imageUrl': 'assets/images/mobil.png',
        'color': 'blue',
        'title': 'Penyewaan Transportasi',
      },
      {
        'action': 'Sewa Alat',
        'imageUrl': 'assets/images/F1.png',
        'color': 'orange',
        'title': 'Penyewaan Alat',
      },
      {
        'action': 'Beli Gas',
        'imageUrl': 'assets/images/F2.png',
        'color': 'green',
        'title': 'Pembelian Gas',
      },
      {
        'action': 'Sewa Fasilitas',
        'imageUrl': 'assets/images/fasilitas.png',
        'color': 'purple',
        'title': 'Fasilitas Umum',
      },
    ];
  }



  Widget _buildElementImage(
    String path, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
  }) {
    String cleanPath = path;
    if (path.contains('F2.png')) {
      cleanPath = 'assets/images/F2.png';
    } else if (path.contains('lapor.png')) {
      cleanPath = 'assets/images/lapor.png';
    } else if (path.contains('F1.png') || path.contains('alat.png')) {
      cleanPath = 'assets/images/F1.png';
    } else if (path.contains('mobil.png')) {
      cleanPath = 'assets/images/mobil.png';
    } else if (path.contains('fasilitas.png')) {
      cleanPath = 'assets/images/fasilitas.png';
    }

    if (cleanPath.startsWith('assets/')) {
      return Image.asset(
        cleanPath,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (c, e, s) => Icon(
          Icons.miscellaneous_services,
          size: width != null ? width * 0.7 : 40,
          color: Colors.blue,
        ),
      );
    }
    return CachedNetworkImage(
      imageUrl: cleanPath,
      cacheManager: CustomCacheManager(),
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: 500,
      httpHeaders: const {
        'Referer': 'https://siladesbeng.inovasia.site/',
        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
      },
      placeholder: (ctx, url) => Container(color: Colors.grey[200]),
      errorWidget: (ctx, url, err) => const Icon(Icons.broken_image, color: Colors.grey),
    );
  }

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadProfileData();
    _fetchUnreadNotifications();
  }

  Future<void> _fetchPublicData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');
      final headers = token != null ? {'Authorization': 'Bearer $token'} : null;

      List<dynamic> newBanners = _banners;
      List<dynamic> newAnnouncements = _announcements;
      List<dynamic> newAvailableServices = _availableServices;
      List<dynamic> newUnitPelayanan = _unitPelayanan;
      List<Map<String, dynamic>> newPopularItems = _popularItems;

      // 1. Fetch Banners
      final fBanners = http.get(Uri.parse('${ApiConfig.baseUrl}/api/banners')).then((res) {
        if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
          final List rawBanners = json.decode(res.body)['data'] ?? [];
          newBanners = rawBanners.map((item) {
            if (item is Map<String, dynamic> && item['image_url'] != null) {
              String imgUrl = item['image_url'].toString();
              imgUrl = imgUrl.replaceFirst('http://siladesbeng', 'https://siladesbeng');
              imgUrl = imgUrl.replaceAll('http://localhost:8000', ApiConfig.baseUrl);
              imgUrl = imgUrl.replaceAll('http://localhost', ApiConfig.baseUrl);
              imgUrl = imgUrl.replaceAll('http://127.0.0.1:8000', ApiConfig.baseUrl);
              imgUrl = imgUrl.replaceAll('http://127.0.0.1', ApiConfig.baseUrl);
              item['image_url'] = imgUrl;
            }
            return item;
          }).where((item) {
            if (item is! Map<String, dynamic>) return false;
            final isActive = item['is_active'];
            if (isActive == false || isActive == 0 || isActive == '0') return false;
            return _resolveBannerUrl(item).isNotEmpty;
          }).toList();
        }
      }).catchError((_) {});

      // 2. Fetch Announcements (with auth headers so visibleTo() returns user's regional announcements)
      final fAnnouncements = http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/announcements'),
        headers: headers,
      ).then((res) {
        if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
          final List data = json.decode(res.body)['data'] ?? [];
          if (data.isNotEmpty) {
            newAnnouncements = data.map((item) {
              if (item is Map<String, dynamic>) {
                List<String> normImgs = [];
                if (item['images'] is List) {
                  for (final raw in (item['images'] as List)) {
                    String u = raw.toString();
                    u = u.replaceFirst('http://siladesbeng', 'https://siladesbeng');
                    u = u.replaceAll('http://localhost:8000', ApiConfig.baseUrl);
                    u = u.replaceAll('http://localhost', ApiConfig.baseUrl);
                    u = u.replaceAll('http://127.0.0.1:8000', ApiConfig.baseUrl);
                    u = u.replaceAll('http://127.0.0.1', ApiConfig.baseUrl);
                    if (u.isNotEmpty) normImgs.add(u);
                  }
                  item['images'] = normImgs;
                }
                if (item['image'] != null && item['image'].toString().trim().isNotEmpty) {
                  String img = item['image'].toString();
                  img = img.replaceFirst('http://siladesbeng', 'https://siladesbeng');
                  img = img.replaceAll('http://localhost:8000', ApiConfig.baseUrl);
                  img = img.replaceAll('http://localhost', ApiConfig.baseUrl);
                  img = img.replaceAll('http://127.0.0.1:8000', ApiConfig.baseUrl);
                  img = img.replaceAll('http://127.0.0.1', ApiConfig.baseUrl);
                  item['image'] = img;
                } else if (normImgs.isNotEmpty) {
                  item['image'] = normImgs.first;
                }
              }
              return item;
            }).toList();
          } else {
            newAnnouncements = [];
          }
        }
      }).catchError((_) { newAnnouncements = []; });

      // 3. Fetch Services
      final fServices = http.get(Uri.parse('${ApiConfig.baseUrl}/api/services')).then((res) {
        if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
          final List rawServices = json.decode(res.body)['data'] ?? [];
          newAvailableServices = rawServices.where((item) {
            if (item is! Map) return false;
            final name = (item['name'] ?? '').toString().toLowerCase();
            final type = (item['type'] ?? '').toString().toLowerCase();
            if (name.contains('pasar') || name.contains('toko') || name.contains('lapor') || name.contains('ambulan')) {
              return false;
            }
            if (type.contains('pasar') || type.contains('toko') || type.contains('lapor') || type.contains('ambulan')) {
              return false;
            }
            return true;
          }).map((item) {
            if (item is Map<String, dynamic> && item['image'] != null) {
              String img = item['image'].toString();
              img = img.replaceFirst('http://siladesbeng', 'https://siladesbeng');
              img = img.replaceAll('http://localhost:8000', ApiConfig.baseUrl);
              img = img.replaceAll('http://localhost', ApiConfig.baseUrl);
              img = img.replaceAll('http://127.0.0.1:8000', ApiConfig.baseUrl);
              img = img.replaceAll('http://127.0.0.1', ApiConfig.baseUrl);
              item['image'] = img;
            }
            return item;
          }).toList();
        }
      }).catchError((_) {});

      // 4. Fetch Unit Pelayanan
      final fUnitPelayanan = http.get(Uri.parse('${ApiConfig.baseUrl}/api/unit-pelayanan'), headers: headers).then((res) {
        if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
          final List data = (json.decode(res.body)['data'] ?? []).where((item) {
            if (item is! Map) return false;
            final title = (item['title'] ?? '').toString().toLowerCase();
            final action = (item['action'] ?? '').toString().toLowerCase();
            return !title.contains('pasar') &&
                !title.contains('toko') &&
                !title.contains('lapor') &&
                !title.contains('ambulan') &&
                !action.contains('pasar') &&
                !action.contains('toko') &&
                !action.contains('lapor') &&
                !action.contains('ambulan');
          }).toList();
          newUnitPelayanan = data.length >= 4 ? data : _getDefaultUnitPelayanan();
        } else {
          newUnitPelayanan = _getDefaultUnitPelayanan();
        }
      }).catchError((_) { newUnitPelayanan = _getDefaultUnitPelayanan(); });

      // 5. Fetch Popular Items
      final fPopular = http.get(Uri.parse('${ApiConfig.baseUrl}/api/popular')).then((res) {
        if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
          final Map<String, dynamic> data = json.decode(res.body);
          if (data['status'] == 'success') {
            newPopularItems = List<Map<String, dynamic>>.from(data['data']).where((item) {
              final type = (item['type'] ?? '').toString().toLowerCase();
              final cat = (item['category'] ?? '').toString().toLowerCase();
              return !type.contains('pasar') &&
                  !cat.contains('pasar') &&
                  !type.contains('lapor') &&
                  !cat.contains('ambulan');
            }).toList();
          }
        }
      }).catchError((_) { newPopularItems = []; });

      // Tunggu semua request selesai
      await Future.wait([fBanners, fAnnouncements, fServices, fUnitPelayanan, fPopular]);

      if (mounted) {
        setState(() {
          _banners = newBanners;
          _announcements = newAnnouncements;
          _availableServices = newAvailableServices;
          _unitPelayanan = newUnitPelayanan;
          _popularItems = newPopularItems;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _unitPelayanan = _getDefaultUnitPelayanan();
        });
      }
    }
  }

  Future<void> _checkLoginAndProceed(String actionName) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token');
    final isBlocked = prefs.getBool('is_blocked') ?? false;

    if (!mounted) return;

    if (token != null && token.isNotEmpty) {
      if (isBlocked) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20.r),
            ),
            title: Row(
              children: [
                Icon(Icons.block, color: Colors.red, size: 30.sp),
                SizedBox(width: 10.w),
                Text(
                  'Akses Dibatasi!',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            content: Text(
              'Anda terdeteksi telah pindah domisili, silakan ajukan mutasi terlebih dahulu.',
              style: TextStyle(fontSize: 15.sp),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'Tutup',
                  style: TextStyle(
                    color: Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onNavigateToProfile();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).primaryColor,
                ),
                child: const Text(
                  'Ke Profil',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        );
        return;
      }

      if (actionName == 'Sewa Alat') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ToolPackageBookingPage()),
        );
      } else if (actionName == 'Beli Gas') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const GasPage()),
        );
      } else if (actionName == 'Sewa Mobil' ||
          actionName == 'Sewa Kendaraan' ||
          actionName == 'Penyewaan Kendaraan' ||
          actionName == 'Sewa Transportasi' ||
          actionName == 'Penyewaan Transportasi' ||
          actionName == 'Ambulans & Bus') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CarRentalPage()),
        );
      } else if (actionName == 'Sewa Fasilitas' ||
          actionName == 'Fasilitas Umum') {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const FacilityRentalPage(initialTabIndex: 0),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Halaman $actionName belum tersedia.')),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anda harus login terlebih dahulu!')),
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      ).then((success) {
        if (success == true) {
          _fetchPublicData(); // Refresh UI after successful login
        }
      });
    }
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 4 && hour < 11) return 'Selamat Pagi';
    if (hour >= 11 && hour < 15) return 'Selamat Siang';
    if (hour >= 15 && hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  @override
  void dispose() {
    // _showcaseView.unregister(); // Prevent unregister on route replace race condition
    _searchController.dispose();
    _assistantPos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (_assistantPos.value.dx == -1) {
            _assistantPos.value = Offset(
              constraints.maxWidth - 68, // pojok kanan rapi tanpa menutup kartu
              constraints.maxHeight - 120, // tepat di atas bottom nav
            );
          }
          return Stack(
            children: [
              SafeArea(
                top: false, // Let PremiumHeader handle the top padding
                child: RefreshIndicator(
                  onRefresh: _fetchPublicData,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PremiumHeader(
                          bottomPadding: 12.0,
                          child: Column(
                            children: [_buildTopProfile(), _buildSearchBar()],
                          ),
                        ),
                        _buildHeroBanner(),
                        _buildUnitPelayanan(),
                        _buildBumdesStoreMini(),
                        _buildKabarDaerah(),
                        const SizedBox(
                          height: 120,
                        ), // Spacing leluasa untuk clearing bottom nav & assistant
                      ],
                    ),
                  ),
                ),
              ),

              // Floating Tanya Assistant (Draggable) — uses ValueListenableBuilder
              // sehingga drag hanya me-rebuild widget ini, bukan seluruh HomePage
              ValueListenableBuilder<Offset>(
                valueListenable: _assistantPos,
                builder: (context, pos, _) {
                  return Positioned(
                    left: pos.dx,
                    top: pos.dy,
                    child: Showcase(
                      titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
                      descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
                      key: _keyAsisten,
                      title: 'Tanya Asisten AI',
                      description: 'Butuh bantuan seputar layanan desa? Ketuk asisten pintar ini untuk bertanya apa saja.',
                      targetShapeBorder: const CircleBorder(),
                      child: GestureDetector(
                      onPanUpdate: (details) {
                        final cur = _assistantPos.value;
                        double newX = cur.dx + details.delta.dx;
                        double newY = cur.dy + details.delta.dy;

                        // Clamp to screen bounds
                        newX = newX.clamp(8.0, constraints.maxWidth - 62);
                        newY = newY.clamp(8.0, constraints.maxHeight - 120);

                        _assistantPos.value = Offset(newX, newY);
                      },
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AssistantPage(),
                          ),
                        );
                      },
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Tombol bulat ringkas Asisten AI agar tidak menutupi kartu produk
                          Container(
                            padding: EdgeInsets.all(3.w),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF2563EB).withValues(alpha: 0.25),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF1D4ED8).withValues(alpha: 0.18),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: CachedNetworkImage(
                                imageUrl: '${ApiConfig.baseUrl}/User/img/logo/logocb.webp',
                                cacheManager: CustomCacheManager(),
                                width: 46,
                                height: 46,
                                fit: BoxFit.cover,
                                memCacheWidth: 256,
                                httpHeaders: const {
                                  'Referer': 'https://siladesbeng.inovasia.site/',
                                  'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
                                },
                                placeholder: (ctx, url) => Container(color: Colors.grey[200]),
                                errorWidget: (ctx, url, err) => const Icon(Icons.smart_toy_rounded, color: Color(0xFF2563EB)),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: -4,
                            right: -2,
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 1.5.h),
                              decoration: BoxDecoration(
                                color: const Color(0xFF2563EB),
                                borderRadius: BorderRadius.circular(8.r),
                                border: Border.all(color: Colors.white, width: 1.2),
                              ),
                              child: Text(
                                'AI',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5.sp,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
                },
              ),
          ],
        );
      },
      ),
    );
  }

  Widget _buildTopProfile() {
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onTap: widget.onNavigateToProfile,
            child: Container(
              padding: EdgeInsets.all(2.w),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withAlpha(80),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(20),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: Colors.white24,
                child: ClipOval(
                  child: (_isLoggedIn && _userImagePath != null)
                      ? Image.file(
                          File(_userImagePath!),
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.person,
                            color: Colors.white,
                            size: 22.sp,
                          ),
                        )
                      : (_isLoggedIn && _userImageUrl != null)
                      ? CachedNetworkImage(
                          imageUrl: _userImageUrl!,
                          cacheManager: CustomCacheManager(),
                          width: 40,
                          height: 40,
                          fit: BoxFit.cover,
                          memCacheWidth: 500,
                          httpHeaders: const {
                            'Referer': 'https://siladesbeng.inovasia.site/',
                            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
                          },
                          placeholder: (ctx, url) => Container(color: Colors.grey[200]),
                          errorWidget: (ctx, url, err) => const Icon(Icons.broken_image, color: Colors.grey),
                        )
                      : Icon(Icons.person, color: Colors.white, size: 22.sp),
                ),
              ),
            ),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Halo, ${_getGreeting()}',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                    fontSize: 11.5.sp,
                  ),
                ),
                SizedBox(height: 1.h),
                Text(
                  _userName,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontSize: 15.sp,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),

          Showcase(
            titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
            descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
            key: _keyNotif,
            title: 'Notifikasi & Info Masuk',
            description: 'Lihat info pengumuman daerah dan status pesanan layanan Anda di sini.',
            targetShapeBorder: const CircleBorder(),
            child: GestureDetector(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const NotificationPage(),
                  ),
                ).then((_) => _fetchUnreadNotifications());
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: EdgeInsets.all(8.w),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(35),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withAlpha(45),
                        width: 1,
                      ),
                    ),
                    child: Icon(
                      Icons.notifications_outlined,
                      color: Colors.white,
                      size: 20.sp,
                    ),
                  ),
                  if (_unreadNotificationCount > 0)
                    Positioned(
                      top: 1.h,
                      right: 1.w,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF2563EB),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Help button removed as per user request
        ],
      ),
    );
  }

  // Slide bawaan dari web. Dipakai HANYA sebagai cadangan kalau banner dari
  // API kosong atau semua gambarnya gagal dimuat — dua file ini juga dikirim
  // API sebagai "Slide Bawaan Sistem", jadi kalau selalu ditempel di depan
  // slide-nya tampil dobel.
  static const List<String> _fallbackBannerUrls = [
    '${ApiConfig.baseUrl}/User/img/elemen/kuncislide1r.png',
    '${ApiConfig.baseUrl}/User/img/elemen/kuncislide2r.png',
  ];

  String _resolveBannerUrl(dynamic banner) {
    if (banner is! Map) return '';
    final url = banner['image_url'];
    if (url != null && url.toString().trim().isNotEmpty) {
      return url.toString().trim();
    }
    final path = banner['image'] ?? banner['image_path'];
    if (path != null && path.toString().trim().isNotEmpty) {
      return '${ApiConfig.baseUrl}/storage/${path.toString().trim()}';
    }
    return '';
  }

  void _markBannerFailed(String url) {
    if (_failedBannerUrls.contains(url)) return;
    // errorWidget dipanggil saat build berlangsung, jadi setState-nya
    // ditunda ke frame berikutnya
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _failedBannerUrls.add(url));
    });
  }

  Widget _buildHeroBanner() {
    // Banner dari API dulu; kalau tidak ada yang bisa tampil baru slide
    // bawaan web; kalau itu pun gagal, tampilkan kartu lokal.
    List<String> urls = _banners
        .map(_resolveBannerUrl)
        .where((url) => url.isNotEmpty && !_failedBannerUrls.contains(url))
        .toSet()
        .toList();

    if (urls.isEmpty) {
      urls = _fallbackBannerUrls
          .where((url) => !_failedBannerUrls.contains(url))
          .toList();
    }

    if (urls.isEmpty) return _buildBannerFallback();

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final double screenWidth = MediaQuery.of(context).size.width;
    final double cardWidth = (screenWidth * 0.94) - 8.w;
    // Sesuaikan proporsi tinggi banner dengan rasio asli aset server (1920x550 = 3.49:1)
    // agar seluruh objek dan teks tampil utuh 100% tanpa terpotong kiri-kanan.
    final double bannerHeight = (cardWidth / 3.49).clamp(98.0, 160.0);
    final int activeIndex =
        _currentBannerIndex >= urls.length ? 0 : _currentBannerIndex;

    return Container(
      margin: EdgeInsets.only(top: 10.h, bottom: 4.h),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CarouselSlider(
            options: CarouselOptions(
              height: bannerHeight,
              autoPlay: urls.length > 1,
              autoPlayInterval: const Duration(seconds: 4),
              autoPlayAnimationDuration: const Duration(milliseconds: 700),
              autoPlayCurve: Curves.fastOutSlowIn,
              enlargeCenterPage: true,
              enlargeFactor: 0.12,
              viewportFraction: 0.94,
              onPageChanged: (index, _) {
                if (mounted && _currentBannerIndex != index) {
                  setState(() => _currentBannerIndex = index);
                }
              },
            ),
            items: urls.map((imageUrl) {
              return Builder(
                builder: (BuildContext context) {
                  return Container(
                    width: screenWidth,
                    margin: EdgeInsets.symmetric(horizontal: 4.0.w),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16.r),
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFE0F2FE),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : const Color(0xFFBAE6FD),
                        width: 0.9,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.22 : 0.07,
                          ),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15.r),
                      child: CachedNetworkImage(
                        imageUrl: imageUrl,
                        cacheManager: CustomCacheManager(),
                        fit: BoxFit.contain,
                        width: double.infinity,
                        height: double.infinity,
                        memCacheWidth: 1080,
                        httpHeaders: const {
                          'Referer': 'https://siladesbeng.inovasia.site/',
                          'User-Agent':
                              'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
                        },
                        placeholder: (ctx, url) => Container(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE0F2FE),
                        ),
                        errorWidget: (ctx, url, err) {
                          // Gambarnya tidak ada di server — buang slide-nya,
                          // jangan pajang ikon rusak
                          _markBannerFailed(url);
                          return Container(
                            color: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFE0F2FE),
                          );
                        },
                      ),
                    ),
                  );
                },
              );
            }).toList(),
          ),
          if (urls.length > 1) ...[
            SizedBox(height: 8.h),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(urls.length, (i) {
                final bool isActive = i == activeIndex;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  margin: EdgeInsets.symmetric(horizontal: 3.w),
                  width: isActive ? 18.w : 6.w,
                  height: 6.h,
                  decoration: BoxDecoration(
                    color: isActive
                        ? Theme.of(context).primaryColor
                        : (isDark
                              ? Colors.white24
                              : const Color(0xFFCBD5E1)),
                    borderRadius: BorderRadius.circular(4.r),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBannerFallback() {
    return Container(
      height: 112.0,
      margin: EdgeInsets.only(top: 10.h, bottom: 6.h, left: 16.w, right: 16.w),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.r),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(15),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(width: 18.w),
          Image.asset(
            'assets/images/logodomain.png',
            width: 62.w,
            height: 62.w,
            cacheWidth: 200,
            fit: BoxFit.contain,
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SegiDaerah',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  'Layanan desa dalam satu genggaman',
                  style: TextStyle(
                    color: Colors.white.withAlpha(210),
                    fontSize: 11.5.sp,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 18.w),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Showcase(
      titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
      descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
      key: _keySearch,
      title: 'Pencarian Cepat',
      description: 'Ketik nama layanan desa, sewa alat, gas LPG, atau kabar desa untuk mencari langsung.',
      targetBorderRadius: BorderRadius.circular(20.r),
      child: Container(
        height: 38,
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(35),
          borderRadius: BorderRadius.circular(20.r),
          border: Border.all(color: Colors.white.withAlpha(50), width: 1),
        ),
        child: TextField(
          controller: _searchController,
          style: TextStyle(color: Colors.white, fontSize: 12.5.sp),
          cursorColor: Colors.white,
          onSubmitted: (value) {
            _performSearch(value);
          },
          decoration: InputDecoration(
            hintText: 'Cari layanan desa, gas, kabar...',
            hintStyle: TextStyle(
              color: Colors.white.withAlpha(180),
              fontSize: 12.sp,
            ),
            border: InputBorder.none,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 12.w,
              vertical: 9.h,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: Colors.white.withAlpha(200),
              size: 18.sp,
            ),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear_rounded,
                      color: Colors.white70,
                      size: 16.sp,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {});
                    },
                  )
                : null,
          ),
        ),
      ),
    );
  }

  void _performSearch(String query) {
    if (query.trim().isEmpty) return;

    // Sembunyikan keyboard
    FocusScope.of(context).unfocus();

    // Navigasi ke Halaman Pencarian Global
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SearchPage(
          initialQuery: query,
          unitPelayanan: _unitPelayanan,
          announcements: _announcements,
          banners: _banners,
          services: _availableServices,
        ),
      ),
    );

    // Kosongkan search bar di home setelah navigasi
    _searchController.clear();
  }

  Widget _buildUnitPelayanan() {
    // Data Unit Pelayanan diambil dari API di _unitPelayanan
    if (_unitPelayanan.isEmpty) {
      return Container(
        margin: EdgeInsets.only(top: 30.h),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    return Showcase(
      titleTextStyle: TextStyle(fontSize: 14.5.sp, fontWeight: FontWeight.w700, color: Color(0xFF0F172A), letterSpacing: -0.2),
      descTextStyle: TextStyle(fontSize: 12.0.sp, fontWeight: FontWeight.w400, color: Color(0xFF475569), height: 1.35),
      key: _keyUnitPelayanan,
      title: 'Layanan Daerah & BUMDes',
      description: 'Pusat layanan digital: Isi ulang Gas LPG, sewa alat, transportasi, hingga fasilitas umum di Kecamatan Bengkalis.',
      targetBorderRadius: BorderRadius.circular(20.r),
      child: Container(
        margin: EdgeInsets.only(
          top: 10.h,
        ), // Jarak atas diperkecil agar lebih dekat dengan banner
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 20.w,
            ), // Samakan margin horizontal dengan seluruh seksi Beranda
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Unit Pelayanan',
                  style: Theme.of(context).textTheme.titleLarge!.copyWith(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white
                        : const Color(0xFF0F172A),
                    fontWeight: FontWeight.w800,
                    fontSize: 17.5.sp,
                    letterSpacing: -0.3,
                  ),
                ),
                if (_unitPelayanan.length > 4)
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _isUnitPelayananExpanded = !_isUnitPelayananExpanded;
                      });
                    },
                    child: Container(
                      width: 32.w,
                      height: 32.w,
                      decoration: BoxDecoration(
                        color: Theme.of(context).primaryColor.withAlpha(20),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: AnimatedRotation(
                          turns: _isUnitPelayananExpanded ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeInOutCubic,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 22.sp,
                            color: Theme.of(context).primaryColor,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(height: 16.h),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20.w),
            child: Column(
              children: [
                // Baris 1: 4 Layanan Utama (Selalu Tampil Penuh & Rapi)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0;
                        i < (_unitPelayanan.length > 4 ? 4 : _unitPelayanan.length);
                        i++) ...[
                      if (i > 0) SizedBox(width: 12.w),
                      Expanded(
                        child: _buildUnitPelayananItem(_unitPelayanan[i]),
                      ),
                    ],
                  ],
                ),

                // Baris 2: Animasi Buka-Tutup Halus (Fade & Slide Seamless)
                if (_unitPelayanan.length > 4)
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 320),
                    firstCurve: Curves.easeInOutCubic,
                    secondCurve: Curves.easeInOutCubic,
                    sizeCurve: Curves.easeInOutCubic,
                    crossFadeState: _isUnitPelayananExpanded
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    firstChild: const SizedBox(width: double.infinity, height: 0),
                    secondChild: Padding(
                      padding: EdgeInsets.only(top: 14.h),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int i = 4; i < _unitPelayanan.length; i++) ...[
                            if (i > 4) SizedBox(width: 12.w),
                            Expanded(
                              child: _buildUnitPelayananItem(_unitPelayanan[i]),
                            ),
                          ],
                          // Slot transparan penyeimbang agar lebar kartu baris 2 persis sama dengan baris 1
                          for (int i = 0; i < (4 - (_unitPelayanan.length - 4)); i++) ...[
                            SizedBox(width: 12.w),
                            const Expanded(child: SizedBox()),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildUnitPelayananItem(dynamic item) {
    Color cardColor = Colors.grey;
    if (item['color'] == 'blue') cardColor = Colors.blueAccent;
    if (item['color'] == 'orange') cardColor = Colors.orangeAccent;
    if (item['color'] == 'red') cardColor = Colors.redAccent;
    if (item['color'] == 'green') cardColor = Colors.green;
    if (item['color'] == 'purple') cardColor = Colors.purple;
    if (item['color'] == 'teal') cardColor = Colors.teal;

    String imgPath =
        item['imageUrl']?.toString() ??
        item['image']?.toString() ??
        '';
    String fallbackAsset = 'assets/images/F2.png';
    final titleLower = (item['title'] ?? '')
        .toString()
        .toLowerCase();
    if (titleLower.contains('gas') ||
        imgPath.contains('F2')) {
      fallbackAsset = 'assets/images/F2.png';
    } else if (titleLower.contains('alat') ||
        imgPath.contains('F1')) {
      fallbackAsset = 'assets/images/F1.png';
    } else if (titleLower.contains('mobil') ||
        titleLower.contains('transportasi') ||
        imgPath.contains('mobil')) {
      fallbackAsset = 'assets/images/mobil.png';
    } else if (titleLower.contains('fasilitas') ||
        titleLower.contains('gedung') ||
        imgPath.contains('fasilitas')) {
      fallbackAsset = 'assets/images/fasilitas.png';
    }

    return GestureDetector(
      onTap: () => _checkLoginAndProceed(item['action']),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 56,
            width: 56,
            padding: EdgeInsets.all(12.w),
            decoration: BoxDecoration(
              color: cardColor.withAlpha(20),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: cardColor.withAlpha(50)),
            ),
            child: imgPath.startsWith('http')
                ? CachedNetworkImage(
                    imageUrl: imgPath,
                    cacheManager: CustomCacheManager(),
                    fit: BoxFit.contain,
                    memCacheWidth: 200,
                    httpHeaders: const {
                      'Referer': 'https://siladesbeng.inovasia.site/',
                      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
                    },
                    placeholder: (ctx, url) => Container(color: Colors.transparent),
                    errorWidget: (ctx, url, err) => Image.asset(
                      fallbackAsset,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.storefront_rounded, color: cardColor),
                    ),
                  )
                : Image.asset(
                    imgPath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Image.asset(
                      fallbackAsset,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          Icon(Icons.apps, color: cardColor),
                    ),
                  ),
          ),
          SizedBox(height: 6.h),
          Text(
            item['title'] ?? '',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5.sp,
              fontWeight: FontWeight.bold,
              height: 1.2,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBumdesStoreMini() {
    if (_popularItems.isEmpty) return const SizedBox.shrink();

    // Filter items based on selected category chip
    final filteredItems = _selectedRekomendasiCategory == 'Semua'
        ? _popularItems
        : _popularItems.where((item) {
            final cat = (item['category'] ?? '').toString().toLowerCase();
            final sel = _selectedRekomendasiCategory.toLowerCase();
            if (sel.contains('gas')) return cat.contains('gas');
            if (sel.contains('alat')) return cat.contains('alat');
            if (sel.contains('transportasi') || sel.contains('kendaraan') || sel.contains('mobil')) {
              return cat.contains('transportasi') || cat.contains('mobil');
            }
            return true;
          }).toList();

    final chips = [
      'Semua',
      'Penjualan Gas',
      'Penyewaan Alat',
      'Penyewaan Transportasi',
    ];

    return Container(
      margin: EdgeInsets.only(top: 14.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Judul & Subjudul
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20.w),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rekomendasi Produk',
                        style: Theme.of(context).textTheme.titleLarge!.copyWith(
                              color: Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              fontWeight: FontWeight.w800,
                              fontSize: 17.5.sp,
                              letterSpacing: -0.3,
                            ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        'Ketersediaan resmi terdekat di wilayah Anda',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white60
                              : const Color(0xFF64748B),
                          fontSize: 11.5.sp,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 10.w),
                GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AllServicesPage(initialServices: _availableServices),
                      ),
                    );
                  },
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 11.w,
                      vertical: 5.h,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).primaryColor.withAlpha(20),
                      borderRadius: BorderRadius.circular(20.r),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Lihat Semua',
                          style: TextStyle(
                            color: Theme.of(context).primaryColor,
                            fontSize: 11.5.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(width: 3.w),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 10.sp,
                          color: Theme.of(context).primaryColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: 12.h),

          // Filter Chips (Pill Buttons)
          SizedBox(
            height: 34.h,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.symmetric(horizontal: 20.w),
              itemCount: chips.length,
              separatorBuilder: (_, _) => SizedBox(width: 8.w),
              itemBuilder: (context, index) {
                final chip = chips[index];
                final isSelected = _selectedRekomendasiCategory == chip;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedRekomendasiCategory = chip;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : (Theme.of(context).brightness == Brightness.dark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.grey.shade100),
                      borderRadius: BorderRadius.circular(20.r),
                      border: Border.all(
                        color: isSelected
                            ? Theme.of(context).primaryColor
                            : (Theme.of(context).brightness == Brightness.dark
                                ? Colors.white12
                                : Colors.grey.shade300),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        chip,
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                          fontSize: 11.5.sp,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          SizedBox(height: 14.h),

          // Horizontal Products List
          if (filteredItems.isEmpty)
            Container(
              margin: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
              padding: EdgeInsets.all(20.w),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(
                  color: Colors.grey.withValues(alpha: 0.15),
                ),
              ),
              child: Center(
                child: Text(
                  'Belum ada produk untuk kategori ini.',
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: Colors.grey,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 252.h,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                itemCount: filteredItems.length > 8 ? 8 : filteredItems.length,
                itemBuilder: (context, index) {
                  final product = filteredItems[index];

                  String name = product['name'] ?? product['nama_produk'] ?? 'Tanpa Nama';
                  dynamic rawPrice = product['price'] ?? product['harga'] ?? 0;
                  double price = (rawPrice is String)
                      ? (double.tryParse(rawPrice) ?? 0)
                      : (rawPrice as num).toDouble();
                  String imageUrl = product['image_url'] ?? '';
                  if (imageUrl.startsWith('http://siladesbeng')) {
                    imageUrl = imageUrl.replaceFirst('http://', 'https://');
                  }
                  String satuan = product['satuan'] != null ? '/ ${product['satuan']}' : '';
                  String type = product['type'] ?? 'alat';
                  String category = product['category'] ?? 'Penyewaan Alat';

                  // Badge Color & Action Button config
                  Color badgeColor;
                  Color actionBtnColor;
                  String actionLabel;
                  String actionTarget;

                  switch (type) {
                    case 'gas':
                      badgeColor = const Color(0xFFEA580C); // Oranye
                      actionBtnColor = const Color(0xFFEA580C);
                      actionLabel = 'Pesan Gas';
                      actionTarget = 'Beli Gas';
                      break;
                    case 'mobil':
                      badgeColor = const Color(0xFF2563EB); // Biru
                      actionBtnColor = const Color(0xFF2563EB);
                      actionLabel = 'Sewa Transportasi';
                      actionTarget = 'Sewa Transportasi';
                      break;
                    case 'fasilitas':
                      badgeColor = const Color(0xFF9333EA); // Ungu
                      actionBtnColor = const Color(0xFF9333EA);
                      actionLabel = 'Ajukan Izin';
                      actionTarget = 'Sewa Fasilitas';
                      break;
                    case 'alat':
                    default:
                      badgeColor = const Color(0xFF059669); // Emerald
                      actionBtnColor = const Color(0xFF059669);
                      actionLabel = 'Sewa Alat';
                      actionTarget = 'Sewa Alat';
                      break;
                  }

                  // Status / Stok Text
                  String statusText = 'Siap Dipesan';
                  if (type == 'fasilitas') {
                    statusText = 'Tersedia izin kegiatan';
                  } else if (product['stock'] != null) {
                    final stockNum = num.tryParse(product['stock'].toString()) ?? 0;
                    if (stockNum > 0) {
                      statusText = 'Stok: $stockNum ${product['satuan'] ?? ''}'.trim();
                    }
                  }

                  return Container(
                    width: 160.w,
                    margin: EdgeInsets.only(right: 12.w, bottom: 6.h),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(
                        color: Colors.grey.withValues(alpha: 0.12),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Gambar + Badge Kategori
                        Stack(
                          children: [
                            Container(
                              height: 118.h,
                              width: double.infinity,
                              padding: type == 'gas'
                                  ? EdgeInsets.all(8.w)
                                  : EdgeInsets.zero,
                              decoration: BoxDecoration(
                                color: Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : (type == 'gas'
                                          ? Colors.white
                                          : const Color(0xFFF8FAFC)),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(15.r),
                                ),
                              ),
                              child: imageUrl.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(15.r),
                                      ),
                                      child: CachedNetworkImage(
                                        imageUrl: imageUrl,
                                        cacheManager: CustomCacheManager(),
                                        fit: type == 'gas'
                                            ? BoxFit.contain
                                            : BoxFit.cover,
                                        memCacheWidth: 400,
                                        httpHeaders: const {
                                          'Referer': 'https://siladesbeng.inovasia.site/',
                                          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
                                        },
                                        placeholder: (ctx, url) => Container(
                                          color: Colors.grey.withValues(alpha: 0.1),
                                          child: const Center(
                                            child: SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            ),
                                          ),
                                        ),
                                        errorWidget: (ctx, url, err) => Center(
                                          child: Icon(Icons.inventory_2_outlined, color: Colors.grey[400], size: 32.sp),
                                        ),
                                      ),
                                    )
                                  : Center(
                                      child: Icon(
                                        Icons.inventory_2_outlined,
                                        color: Colors.grey[400],
                                        size: 32.sp,
                                      ),
                                    ),
                            ),
                            // Category Badge
                            Positioned(
                              top: 6.h,
                              left: 6.w,
                              child: Container(
                                padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                                decoration: BoxDecoration(
                                  color: badgeColor,
                                  borderRadius: BorderRadius.circular(6.r),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                                child: Text(
                                  category,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 8.5.sp,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        // Info Produk (Nama, Harga, Stok)
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12.sp,
                                        height: 1.2,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    SizedBox(height: 3.h),
                                    Text(
                                      '${NumberFormat.currency(
                                        locale: 'id',
                                        symbol: 'Rp',
                                        decimalDigits: 0,
                                      ).format(price)} $satuan'.trim(),
                                      style: TextStyle(
                                        color: const Color(0xFF115789),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 11.5.sp,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    SizedBox(height: 2.h),
                                    Text(
                                      statusText,
                                      style: TextStyle(
                                        color: Theme.of(context).brightness == Brightness.dark
                                            ? Colors.white54
                                            : Colors.grey[500],
                                        fontSize: 9.5.sp,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),

                                // Tombol Aksi Langsung
                                SizedBox(
                                  width: double.infinity,
                                  height: 28.h,
                                  child: ElevatedButton(
                                    onPressed: () => _checkLoginAndProceed(actionTarget),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: actionBtnColor,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: EdgeInsets.zero,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8.r),
                                      ),
                                    ),
                                    child: Text(
                                      actionLabel,
                                      style: TextStyle(
                                        fontSize: 10.sp,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildKabarDaerah() {
    return Container(
      margin: EdgeInsets.only(top: 30.h),
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kabar dan Informasi Daerah',
                      style: Theme.of(context).textTheme.titleLarge!.copyWith(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : const Color(0xFF0F172A),
                        fontSize: 17.5.sp,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Text(
                      'Pengumuman dan agenda terbaru',
                      style: TextStyle(fontSize: 12.sp, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () {
                  widget.onNavigateToNews();
                },
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 6.h,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).primaryColor.withAlpha(20),
                    borderRadius: BorderRadius.circular(20.r),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Semua',
                        style: TextStyle(
                          color: Theme.of(context).primaryColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12.sp,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Icon(
                        Icons.arrow_forward_ios,
                        size: 10.sp,
                        color: Theme.of(context).primaryColor,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          SizedBox(
            height: _announcements.isEmpty ? 60 : 220,
            child: _announcements.isEmpty
                ? _buildEmptyNewsState(context)
                : ListView.builder(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: _announcements.length,
                    itemBuilder: (context, index) {
                      final ann = _announcements[index];
                      return GestureDetector(
                        onTap: () {
                          if (ann['title'] == 'Tidak ada pengumuman') return;
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  NewsDetailPage(newsItem: ann),
                            ),
                          );
                        },
                        child: _buildTerbaruCard(
                          ann['title']?.toString() ?? 'Tidak ada judul',
                          ann['image']?.toString() ??
                              'https://cdn-icons-png.flaticon.com/512/3176/3176298.png',
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyNewsState(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Text(
        'Belum ada informasi terbaru saat ini.',
        style: TextStyle(
          color: isDark ? Colors.white60 : Colors.grey[600],
          fontSize: 14.sp,
        ),
      ),
    );
  }

  Widget _buildTerbaruCard(String title, String imageUrl) {
    return Container(
      width: 280,
      margin: EdgeInsets.only(right: 16.w, bottom: 8.h),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
            child: _buildElementImage(
              imageUrl,
              width: double.infinity,
              height: 120,
              fit: BoxFit.cover,
            ),
          ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.all(12.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Hari ini',
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium!.copyWith(fontSize: 10.sp),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6.w,
                          vertical: 2.h,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber,
                          borderRadius: BorderRadius.circular(5.r),
                        ),
                        child: Text(
                          'Baru',
                          style: TextStyle(
                            fontSize: 8.sp,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium!.copyWith(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
