import 'package:flutter/material.dart';
import 'package:siladesbeng_mobile/widgets/custom_cached_image.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/api_config.dart';
import 'package:siladesbeng_mobile/features/auth/login_page.dart';
import 'package:siladesbeng_mobile/features/rental/tool_package_booking_page.dart';
import 'package:siladesbeng_mobile/features/gas/gas_page.dart';
import 'package:siladesbeng_mobile/features/rental/facility_rental_page.dart';
import 'package:siladesbeng_mobile/features/rental/car_rental_page.dart';

class AllServicesPage extends StatefulWidget {
  final List<dynamic> initialServices;

  const AllServicesPage({super.key, required this.initialServices});

  @override
  State<AllServicesPage> createState() => _AllServicesPageState();
}

class _AllServicesPageState extends State<AllServicesPage> {
  List<dynamic> _services = [];
  bool _isLoading = false;
  String _selectedTypeFilter = 'semua';

  static const List<Map<String, String>> _categoryFilters = [
    {'key': 'semua', 'label': 'Semua'},
    {'key': 'rental', 'label': 'Sewa Alat'},
    {'key': 'gas', 'label': 'Gas LPG'},
    {'key': 'mobil', 'label': 'Transportasi'},
    {'key': 'fasilitas', 'label': 'Fasilitas'},
  ];

  List<dynamic> get _filteredServices {
    if (_selectedTypeFilter == 'semua') return _services;
    return _services.where((item) {
      if (item is! Map) return false;
      final type = (item['type'] ?? 'rental').toString().toLowerCase();
      if (_selectedTypeFilter == 'rental') {
        return type == 'rental' || type == 'alat' || type.isEmpty;
      }
      return type == _selectedTypeFilter;
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialServices.isNotEmpty) {
      _services = _filterActiveServices(widget.initialServices);
    } else {
      _fetchServices();
    }
  }

  List<dynamic> _filterActiveServices(List<dynamic> list) {
    return list.where((item) {
      if (item is! Map) return false;
      final name = (item['name'] ?? '').toString().toLowerCase();
      final type = (item['type'] ?? '').toString().toLowerCase();
      if (name.contains('pasar') ||
          name.contains('toko') ||
          name.contains('lapor') ||
          name.contains('ambulan')) {
        return false;
      }
      if (type.contains('pasar') ||
          type.contains('toko') ||
          type.contains('lapor') ||
          type.contains('ambulan')) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _fetchServices() async {
    setState(() => _isLoading = true);
    try {
      final res = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/services'),
      );
      if (res.statusCode == 200 && res.body.trim().startsWith('{')) {
        if (!mounted) return;
        final rawList = json.decode(res.body)['data'] ?? [];
        setState(() {
          _services = _filterActiveServices(rawList);
          _isLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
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
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Row(
              children: [
                Icon(Icons.block, color: Colors.red, size: 30),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Akses Dibatasi!',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: const Text(
              'Anda terdeteksi telah pindah domisili, silakan ajukan mutasi terlebih dahulu.',
              style: TextStyle(fontSize: 15),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tutup'),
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
          actionName == 'Sewa Transportasi' ||
          actionName == 'Penyewaan Transportasi') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CarRentalPage()),
        );
      } else if (actionName == 'Sewa Fasilitas') {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const FacilityRentalPage(initialTabIndex: 0),
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anda harus login terlebih dahulu!')),
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
    }
  }

  Widget _buildPremiumServiceCard(Map<String, dynamic> item) {
    Color typeColor;
    String typeLabel;
    String actionName;

    switch (item['type']) {
      case 'gas':
        typeColor = Colors.green;
        typeLabel = 'Gas';
        actionName = 'Beli Gas';
        break;
      case 'mobil':
        typeColor = Colors.blue;
        typeLabel = 'Transportasi';
        actionName = 'Sewa Transportasi';
        break;
      case 'fasilitas':
        typeColor = Colors.purple;
        typeLabel = 'Fasilitas';
        actionName = 'Sewa Fasilitas';
        break;
      case 'rental':
      default:
        typeColor = Colors.orange;
        typeLabel = 'Sewa Alat';
        actionName = 'Sewa Alat';
        break;
    }

    final formatCurrency = NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    );
    double priceVal = 0;
    if (item['price'] != null) {
      if (item['price'] is String) {
        priceVal = double.tryParse(item['price'].toString()) ?? 0;
      } else if (item['price'] is num) {
        priceVal = (item['price'] as num).toDouble();
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rawUnit = (item['satuan'] ?? item['unit'] ?? '').toString().trim();
    final unitSuffix = rawUnit.isNotEmpty ? ' / $rawUnit' : '';

    return GestureDetector(
      onTap: () {
        _checkLoginAndProceed(actionName);
      },
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(15),
                  ),
                  child: Container(
                    height: 124,
                    width: double.infinity,
                    padding: item['type'] == 'gas'
                        ? const EdgeInsets.all(8)
                        : EdgeInsets.zero,
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : (item['type'] == 'gas'
                              ? Colors.white
                              : const Color(0xFFF1F5F9)),
                    child: CustomCachedImage(
                      item['image'] ?? '',
                      fit: item['type'] == 'gas'
                          ? BoxFit.contain
                          : BoxFit.cover,
                      width: double.infinity,
                      height: 124,
                      errorBuilder: (c, e, s) => Center(
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          color: Colors.grey.withValues(alpha: 0.45),
                          size: 36,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: typeColor.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Text(
                      typeLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      (item['name'] ?? '').toString().trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        height: 1.28,
                        color: Theme.of(context).textTheme.bodyLarge?.color,
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            priceVal == 0
                                ? 'Gratis'
                                : '${formatCurrency.format(priceVal)}$unitSuffix',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Theme.of(context).primaryColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).primaryColor.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: Theme.of(context).primaryColor,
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Semua Layanan',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
            fontSize: 17,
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _services.isEmpty
          ? const Center(child: Text('Tidak ada layanan tersedia.'))
          : Column(
              children: [
                SizedBox(
                  height: 52,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    itemCount: _categoryFilters.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (ctx, i) {
                      final filter = _categoryFilters[i];
                      final isSelected = _selectedTypeFilter == filter['key'];
                      return GestureDetector(
                        onTap: () {
                          setState(() => _selectedTypeFilter = filter['key']!);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Theme.of(context).primaryColor
                                : (isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : Colors.white),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelected
                                  ? Theme.of(context).primaryColor
                                  : (isDark
                                        ? Colors.white12
                                        : const Color(0xFFCBD5E1)),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              filter['label']!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : (isDark
                                          ? Colors.white70
                                          : const Color(0xFF334155)),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: _filteredServices.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'Belum ada layanan pada kategori ini.',
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B),
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: _fetchServices,
                          child: GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  mainAxisExtent: 222,
                                ),
                            itemCount: _filteredServices.length,
                            itemBuilder: (context, index) {
                              return _buildPremiumServiceCard(
                                _filteredServices[index],
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}
