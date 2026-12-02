import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:siladesbeng_mobile/core/theme.dart';
import 'package:siladesbeng_mobile/services/region_directory_service.dart';
import 'package:siladesbeng_mobile/widgets/custom_cached_image.dart';

class RegionDirectoryPage extends StatefulWidget {
  final int? initialRegionId;

  const RegionDirectoryPage({super.key, this.initialRegionId});

  @override
  State<RegionDirectoryPage> createState() => _RegionDirectoryPageState();
}

class _RegionDirectoryPageState extends State<RegionDirectoryPage> {
  final RegionDirectoryService _service = RegionDirectoryService();

  bool _isLoadingHierarchy = true;
  bool _isLoadingProfile = true;

  List<Map<String, dynamic>> _desas = [];
  Map<String, dynamic>? _selectedDesa;

  Map<String, dynamic>? _currentRegion;
  List<dynamic> _structure = [];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoadingHierarchy = true;
      _isLoadingProfile = true;
    });

    final hierarchyData = await _service.getHierarchy();
    final prefs = await SharedPreferences.getInstance();
    final savedDesaName = (prefs.getString('profile_desa') ?? '').trim();

    if (!mounted) return;

    if (hierarchyData != null) {
      final List<dynamic> kecamatans =
          (hierarchyData['kecamatans'] as List<dynamic>?) ?? [];
      final List<Map<String, dynamic>> extractedDesas = [];

      // Selaras dengan website: hanya menampilkan Desa / Kelurahan di Kecamatan Bengkalis
      for (final kec in kecamatans) {
        if (kec is! Map) continue;
        final kecName = (kec['name'] ?? '').toString().toLowerCase();
        if (kecamatans.length > 1 && !kecName.contains('bengkalis')) {
          continue;
        }
        final rawDesas = (kec['desas'] as List<dynamic>?) ?? [];
        for (final d in rawDesas) {
          if (d is Map) {
            extractedDesas.add(Map<String, dynamic>.from(d));
          }
        }
      }

      Map<String, dynamic>? initialDesa;
      if (extractedDesas.isNotEmpty) {
        if (widget.initialRegionId != null) {
          for (final d in extractedDesas) {
            if (int.tryParse('${d['id']}') == widget.initialRegionId) {
              initialDesa = d;
              break;
            }
          }
        }

        if (initialDesa == null && savedDesaName.isNotEmpty) {
          final lowerSaved = savedDesaName.toLowerCase();
          for (final d in extractedDesas) {
            final name = (d['name'] ?? '').toString().toLowerCase();
            if (name == lowerSaved || name.contains(lowerSaved)) {
              initialDesa = d;
              break;
            }
          }
        }

        if (initialDesa == null) {
          for (final d in extractedDesas) {
            final name = (d['name'] ?? '').toString().toLowerCase();
            if (name.contains('pematang duku timur')) {
              initialDesa = d;
              break;
            }
          }
        }

        initialDesa ??= extractedDesas.first;
      }

      setState(() {
        _desas = extractedDesas;
        _selectedDesa = initialDesa;
        _isLoadingHierarchy = false;
      });

      final desaId = int.tryParse('${initialDesa?['id'] ?? ''}');
      if (desaId != null) {
        await _fetchProfile(desaId);
      } else if (mounted) {
        setState(() => _isLoadingProfile = false);
      }
    } else {
      setState(() {
        _isLoadingHierarchy = false;
        _isLoadingProfile = false;
      });
    }
  }

  Future<void> _fetchProfile(int regionId) async {
    setState(() {
      _isLoadingProfile = true;
    });

    final profileData = await _service.getProfile(regionId);
    if (!mounted) return;

    if (profileData != null) {
      final structure = (profileData['structure'] as List<dynamic>?) ?? [];
      setState(() {
        _currentRegion = profileData['region'] is Map
            ? Map<String, dynamic>.from(profileData['region'] as Map)
            : null;
        _structure = structure;
        _isLoadingProfile = false;
      });
    } else {
      final fallbackName =
          (_selectedDesa?['name'] ?? 'Desa / Kelurahan').toString();
      final fallbackType = fallbackName.toLowerCase().startsWith('kelurahan')
          ? 'kelurahan'
          : 'desa';
      setState(() {
        _currentRegion = {
          'id': regionId,
          'name': fallbackName,
          'type': fallbackType,
        };
        _structure = [];
        _isLoadingProfile = false;
      });
    }
  }

  void _onDesaChanged(Map<String, dynamic> newDesa) {
    setState(() {
      _selectedDesa = newDesa;
    });
    final desaId = int.tryParse('${newDesa['id']}');
    if (desaId != null) {
      _fetchProfile(desaId);
    }
  }

  Future<void> _launchWhatsApp(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('https://wa.me/${clean.replaceAll('+', '')}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka WhatsApp')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryBlue = AppTheme.primaryLight;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.bgDark : AppTheme.bgLight,
      appBar: AppBar(
        title: Text(
          'Profil & Struktur Desa',
          style: GoogleFonts.inter(
            fontWeight: FontWeight.bold,
            fontSize: 18.sp,
            color: Colors.white,
          ),
        ),
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'Segarkan',
            onPressed: () {
              final desaId = int.tryParse('${_selectedDesa?['id'] ?? ''}');
              if (desaId != null) {
                _fetchProfile(desaId);
              } else {
                _loadInitialData();
              }
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: primaryBlue,
        onRefresh: () async {
          final desaId = int.tryParse('${_selectedDesa?['id'] ?? ''}');
          if (desaId != null) {
            await _fetchProfile(desaId);
          } else {
            await _loadInitialData();
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Pemilih Desa / Kelurahan (Khusus Kecamatan Bengkalis — tanpa tingkat Camat)
              _buildDesaSelectorSection(isDark, primaryBlue),

              // 2. Kartu Header Profil Desa
              _buildRegionHeaderCard(isDark, primaryBlue),

              // 2b. Profil Singkat Desa (jika diisi oleh Admin Desa pada backend)
              _buildProfileTextCard(isDark, primaryBlue),

              SizedBox(height: 12.h),

              // 3. Struktur Organisasi Pemerintahan Desa
              _isLoadingProfile
                  ? _buildLoadingSkeleton(isDark)
                  : _buildStructureSection(isDark, primaryBlue),

              SizedBox(height: 36.h),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesaSelectorSection(bool isDark, Color primaryBlue) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.cardDark : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 30 : 10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.location_city_rounded, size: 17.sp, color: primaryBlue),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  'Desa / Kelurahan • Kecamatan Bengkalis',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          InkWell(
            onTap: _isLoadingHierarchy || _desas.isEmpty
                ? null
                : () => _showDesaPicker(context, isDark, primaryBlue),
            borderRadius: BorderRadius.circular(14.r),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14.r),
                border: Border.all(
                  color: _selectedDesa != null
                      ? primaryBlue
                      : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(7.w),
                    decoration: BoxDecoration(
                      color: primaryBlue.withAlpha(25),
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: Icon(
                      Icons.place_rounded,
                      size: 18.sp,
                      color: primaryBlue,
                    ),
                  ),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pilih Desa / Kelurahan',
                          style: GoogleFonts.inter(
                            fontSize: 10.5.sp,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? Colors.white38
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        SizedBox(height: 1.h),
                        Text(
                          _selectedDesa != null
                              ? (_selectedDesa!['name'] ?? '').toString()
                              : (_isLoadingHierarchy
                                    ? 'Memuat daftar desa...'
                                    : 'Belum ada desa tersedia'),
                          style: GoogleFonts.inter(
                            fontSize: 13.5.sp,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.unfold_more_rounded,
                    size: 18.sp,
                    color: _desas.isEmpty ? Colors.grey : primaryBlue,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDesaPicker(BuildContext context, bool isDark, Color primaryBlue) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = _desas.where((d) {
              final name = (d['name'] ?? '').toString().toLowerCase();
              return name.contains(query.toLowerCase());
            }).toList();

            return Container(
              height: MediaQuery.of(context).size.height * 0.75,
              decoration: BoxDecoration(
                color: isDark ? AppTheme.cardDark : Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
              ),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      margin: EdgeInsets.only(top: 10.h, bottom: 8.h),
                      width: 40.w,
                      height: 4.h,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(2.r),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 20.w,
                      vertical: 8.h,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pilih Desa / Kelurahan',
                                style: GoogleFonts.inter(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                'Kecamatan Bengkalis (${_desas.length} wilayah)',
                                style: GoogleFonts.inter(
                                  fontSize: 12.sp,
                                  color: primaryBlue,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    child: TextField(
                      onChanged: (val) => setModalState(() => query = val),
                      style: GoogleFonts.inter(
                        fontSize: 13.5.sp,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      decoration: InputDecoration(
                        hintText: 'Cari nama desa atau kelurahan...',
                        hintStyle: GoogleFonts.inter(
                          fontSize: 13.sp,
                          color: isDark
                              ? Colors.white38
                              : const Color(0xFF94A3B8),
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: primaryBlue,
                          size: 20.sp,
                        ),
                        filled: true,
                        fillColor: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9),
                        contentPadding: EdgeInsets.symmetric(vertical: 10.h),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.r),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 12.h),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              'Tidak ada desa atau kelurahan yang cocok.',
                              style: GoogleFonts.inter(
                                fontSize: 13.sp,
                                color: isDark
                                    ? Colors.white54
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: EdgeInsets.symmetric(horizontal: 16.w),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final desa = filtered[index];
                              final isSelected =
                                  _selectedDesa != null &&
                                  _selectedDesa!['id'] == desa['id'];

                              return Container(
                                margin: EdgeInsets.only(bottom: 6.h),
                                child: ListTile(
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12.w,
                                    vertical: 2.h,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12.r),
                                  ),
                                  tileColor: isSelected
                                      ? primaryBlue.withAlpha(isDark ? 40 : 20)
                                      : Colors.transparent,
                                  leading: Container(
                                    padding: EdgeInsets.all(8.w),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white10
                                          : const Color(0xFFF1F5F9),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.place_rounded,
                                      color: isSelected
                                          ? primaryBlue
                                          : (isDark
                                                ? Colors.white70
                                                : const Color(0xFF475569)),
                                      size: 20.sp,
                                    ),
                                  ),
                                  title: Text(
                                    (desa['name'] ?? '').toString(),
                                    style: GoogleFonts.inter(
                                      fontSize: 13.5.sp,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? primaryBlue
                                          : (isDark
                                                ? Colors.white
                                                : const Color(0xFF1E293B)),
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Pemerintahan Desa / Kelurahan',
                                    style: GoogleFonts.inter(
                                      fontSize: 11.5.sp,
                                      color: isDark
                                          ? Colors.white54
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                  trailing: isSelected
                                      ? Icon(
                                          Icons.check_circle_rounded,
                                          color: primaryBlue,
                                          size: 20.sp,
                                        )
                                      : null,
                                  onTap: () {
                                    Navigator.pop(context);
                                    _onDesaChanged(desa);
                                  },
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRegionHeaderCard(bool isDark, Color primaryBlue) {
    final regionName =
        (_currentRegion?['name'] ??
                _selectedDesa?['name'] ??
                'Desa / Kelurahan')
            .toString();
    final isKelurahan =
        (_currentRegion?['type']?.toString().toLowerCase() == 'kelurahan') ||
        regionName.toLowerCase().startsWith('kelurahan');
    final badgeLabel = isKelurahan ? 'KELURAHAN' : 'DESA';
    final services =
        (_currentRegion?['active_services'] as List<dynamic>?) ?? [];
    final contactPhone = _currentRegion?['contact_phone']?.toString().trim();

    return Container(
      margin: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 6.h),
      padding: EdgeInsets.all(18.w),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0369A1),
            primaryBlue,
            const Color(0xFF38BDF8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: [
          BoxShadow(
            color: primaryBlue.withAlpha(65),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(45),
              borderRadius: BorderRadius.circular(30.r),
              border: Border.all(color: Colors.white.withAlpha(80), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.verified_rounded,
                  color: Colors.white,
                  size: 14,
                ),
                SizedBox(width: 6.w),
                Text(
                  badgeLabel,
                  style: GoogleFonts.inter(
                    fontSize: 10.5.sp,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 10.h),
          Text(
            regionName,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 20.sp,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.3,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            'Struktur Organisasi dan Tata Kerja Pemerintahan',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 12.sp,
              fontWeight: FontWeight.w400,
              color: Colors.white.withAlpha(220),
            ),
          ),
          if (services.isNotEmpty) ...[
            SizedBox(height: 14.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 6.h,
              alignment: WrapAlignment.center,
              children: services.map((s) {
                return Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 9.w,
                    vertical: 3.h,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(35),
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    s.toString(),
                    style: GoogleFonts.inter(
                      fontSize: 10.5.sp,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          if (contactPhone != null && contactPhone.isNotEmpty) ...[
            SizedBox(height: 14.h),
            ElevatedButton.icon(
              onPressed: () => _launchWhatsApp(contactPhone),
              icon: const Icon(
                Icons.chat_bubble_rounded,
                size: 16,
                color: Color(0xFF10B981),
              ),
              label: Text(
                'Hubungi Kantor Desa',
                style: GoogleFonts.inter(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF0F172A),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25.r),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: 16.w,
                  vertical: 8.h,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProfileTextCard(bool isDark, Color primaryBlue) {
    final rawText = (_currentRegion?['profile_text'] ?? '').toString().trim();
    final cleanText = rawText
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleanText.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 4.h),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 25 : 8),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 17.sp,
                color: primaryBlue,
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  'Profil Singkat Wilayah',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 8.h),
          Text(
            cleanText,
            style: GoogleFonts.inter(
              fontSize: 12.5.sp,
              height: 1.55,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
        ],
      ),
    );
  }

  List<dynamic> _normalizeStructure(List<dynamic> rawStructure) {
    if (rawStructure.isEmpty) return [];

    final List<dynamic> normalized = [];
    for (final group in rawStructure) {
      final level = group['level'] ?? 1;
      final levelName = group['level_name'] ?? 'Tingkat $level';
      final members = List<dynamic>.from(group['members'] ?? []);

      if (level == 1 && members.length > 1) {
        final mainLeaders = <dynamic>[];
        final deputies = <dynamic>[];
        for (final m in members) {
          final pos = (m['position'] ?? '').toString().toLowerCase();
          if (pos.contains('wakil') || pos.contains('sekretaris')) {
            deputies.add(m);
          } else {
            mainLeaders.add(m);
          }
        }
        if (mainLeaders.isNotEmpty) {
          normalized.add({
            'level': 1,
            'level_name': levelName,
            'members': mainLeaders,
          });
        }
        if (deputies.isNotEmpty) {
          normalized.add({
            'level': 2,
            'level_name': 'Sekretariat Desa',
            'members': deputies,
          });
        }
      } else {
        normalized.add({
          'level': level,
          'level_name': levelName,
          'members': members,
        });
      }
    }
    return normalized;
  }

  Widget _buildStructureSection(bool isDark, Color primaryBlue) {
    final normalizedStructure = _normalizeStructure(_structure);
    if (normalizedStructure.isEmpty) {
      return _buildEmptyState(isDark, primaryBlue);
    }

    return Column(
      children: normalizedStructure.map((levelGroup) {
        final level = levelGroup['level'] ?? 1;
        final levelName = levelGroup['level_name'] ?? 'Tingkat $level';
        final members = (levelGroup['members'] as List<dynamic>?) ?? [];

        final isTopLeaderLevel = (level == 1);
        final isDeputyLevel = (level == 2);

        return Container(
          margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildLevelHeader(isDark, level, levelName, primaryBlue),
              SizedBox(height: 12.h),
              if (isTopLeaderLevel)
                ...members.map(
                  (member) => Center(
                    child: Container(
                      margin: EdgeInsets.only(bottom: 8.h),
                      width: 225.w,
                      height: 265.h,
                      child: _buildMemberCard(
                        isDark,
                        member,
                        primaryBlue,
                        isTopLeader: true,
                      ),
                    ),
                  ),
                )
              else if (members.length == 1)
                Center(
                  child: SizedBox(
                    width: 210.w,
                    height: 250.h,
                    child: _buildMemberCard(
                      isDark,
                      members.first,
                      primaryBlue,
                      isDeputy: isDeputyLevel,
                    ),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12.w,
                    mainAxisSpacing: 12.h,
                    mainAxisExtent: 232.h,
                  ),
                  itemCount: members.length,
                  itemBuilder: (context, index) {
                    return _buildMemberCard(
                      isDark,
                      members[index],
                      primaryBlue,
                    );
                  },
                ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLevelHeader(
    bool isDark,
    int level,
    String levelName,
    Color primaryBlue,
  ) {
    Color badgeColor;
    IconData badgeIcon;

    switch (level) {
      case 1:
        badgeColor = const Color(0xFFD97706);
        badgeIcon = Icons.military_tech_rounded;
        break;
      case 2:
        badgeColor = const Color(0xFF0284C7);
        badgeIcon = Icons.stars_rounded;
        break;
      case 3:
        badgeColor = const Color(0xFF059669);
        badgeIcon = Icons.workspace_premium_rounded;
        break;
      default:
        badgeColor = const Color(0xFF64748B);
        badgeIcon = Icons.group_rounded;
        break;
    }

    return Row(
      children: [
        Container(
          padding: EdgeInsets.all(6.w),
          decoration: BoxDecoration(
            color: badgeColor.withAlpha(isDark ? 45 : 25),
            shape: BoxShape.circle,
          ),
          child: Icon(badgeIcon, size: 16.sp, color: badgeColor),
        ),
        SizedBox(width: 8.w),
        Flexible(
          child: Text(
            levelName.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 12.5.sp,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: Container(
            height: 1.5,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [badgeColor.withAlpha(120), Colors.transparent],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInitialAvatar(String name, Color accentColor, bool isTopLeader) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    final initials = parts.isEmpty
        ? 'PD'
        : (parts.length == 1
              ? parts.first.substring(0, math.min(2, parts.first.length))
              : '${parts.first[0]}${parts[1][0]}')
            .toUpperCase();

    return Center(
      child: Container(
        width: isTopLeader ? 72.w : 62.w,
        height: isTopLeader ? 72.w : 62.w,
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.14),
          shape: BoxShape.circle,
          border: Border.all(
            color: accentColor.withValues(alpha: 0.35),
            width: 1.5,
          ),
        ),
        child: Center(
          child: Text(
            initials,
            style: GoogleFonts.inter(
              fontSize: isTopLeader ? 22.sp : 18.sp,
              fontWeight: FontWeight.w800,
              color: accentColor,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberCard(
    bool isDark,
    dynamic member,
    Color primaryBlue, {
    bool isTopLeader = false,
    bool isDeputy = false,
  }) {
    final name = (member['name'] ?? 'Perangkat Desa').toString();
    final position = (member['position'] ?? 'Perangkat').toString();
    String photoUrl = (member['photo_url'] ?? '').toString().trim();
    if (photoUrl.startsWith('http://siladesbeng')) {
      photoUrl = photoUrl.replaceFirst('http://', 'https://');
    }

    const accentGold = Color(0xFFD97706);
    final accentColor = isTopLeader ? accentGold : primaryBlue;
    final cardBorderColor = isTopLeader
        ? accentGold.withAlpha(isDark ? 160 : 120)
        : (isDeputy
              ? primaryBlue.withAlpha(isDark ? 140 : 100)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)));

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: cardBorderColor,
          width: isTopLeader ? 1.8 : 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: isTopLeader
                ? accentGold.withAlpha(isDark ? 40 : 22)
                : Colors.black.withAlpha(isDark ? 35 : 10),
            blurRadius: isTopLeader ? 14 : 9,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  margin: EdgeInsets.all(8.w),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(12.r),
                      topRight: Radius.circular(24.r),
                      bottomLeft: Radius.circular(24.r),
                      bottomRight: Radius.circular(12.r),
                    ),
                    border: Border.all(
                      color: accentColor.withAlpha(isDark ? 70 : 35),
                      width: 1.2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(11.r),
                      topRight: Radius.circular(23.r),
                      bottomLeft: Radius.circular(23.r),
                      bottomRight: Radius.circular(11.r),
                    ),
                    child: photoUrl.isNotEmpty
                        ? CustomCachedImage(
                            photoUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                _buildInitialAvatar(
                                  name,
                                  accentColor,
                                  isTopLeader,
                                ),
                          )
                        : _buildInitialAvatar(name, accentColor, isTopLeader),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(10.w, 2.h, 10.w, 10.h),
                child: Column(
                  children: [
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: isTopLeader ? 13.5.sp : 12.sp,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    SizedBox(height: 4.h),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8.w,
                        vertical: 2.5.h,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withAlpha(isDark ? 35 : 20),
                        borderRadius: BorderRadius.circular(10.r),
                      ),
                      child: Text(
                        position,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 10.5.sp,
                          fontWeight: FontWeight.w600,
                          color: isTopLeader
                              ? (isDark
                                    ? Colors.amber[300]
                                    : const Color(0xFFB45309))
                              : primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isTopLeader)
            Positioned(
              top: 6.h,
              right: 6.w,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                  ),
                  borderRadius: BorderRadius.circular(12.r),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.amber.withAlpha(100),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.workspace_premium_rounded,
                      size: 12.sp,
                      color: Colors.white,
                    ),
                    SizedBox(width: 3.w),
                    Text(
                      'PIMPINAN',
                      style: GoogleFonts.inter(
                        fontSize: 9.sp,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, Color primaryBlue) {
    final regionName =
        (_currentRegion?['name'] ?? _selectedDesa?['name'] ?? 'Desa ini')
            .toString();

    return Container(
      margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 10.h),
      padding: EdgeInsets.all(24.w),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: primaryBlue.withAlpha(isDark ? 35 : 20),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.groups_outlined,
              size: 42.sp,
              color: primaryBlue,
            ),
          ),
          SizedBox(height: 14.h),
          Text(
            'Bagan Struktur Belum Tersedia',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 15.sp,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            'Struktur perangkat desa untuk $regionName belum diisi oleh Admin Desa.',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 12.sp,
              fontWeight: FontWeight.w400,
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingSkeleton(bool isDark) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Column(
        children: [
          Container(
            height: 22.h,
            width: 160.w,
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : Colors.grey[300],
              borderRadius: BorderRadius.circular(8.r),
            ),
          ),
          SizedBox(height: 14.h),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12.w,
              mainAxisSpacing: 12.h,
              mainAxisExtent: 220.h,
            ),
            itemCount: 4,
            itemBuilder: (context, index) {
              return Container(
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.cardDark : Colors.white,
                  borderRadius: BorderRadius.circular(18.r),
                  border: Border.all(
                    color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        margin: EdgeInsets.all(8.w),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white10 : Colors.grey[200],
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                      ),
                    ),
                    Container(
                      margin: EdgeInsets.symmetric(
                        horizontal: 16.w,
                        vertical: 4.h,
                      ),
                      height: 12.h,
                      color: isDark ? Colors.white10 : Colors.grey[200],
                    ),
                    Container(
                      margin: EdgeInsets.only(bottom: 12.h),
                      width: 60.w,
                      height: 10.h,
                      color: isDark ? Colors.white10 : Colors.grey[200],
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
