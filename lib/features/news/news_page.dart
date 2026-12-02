import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/verification_guard.dart';
import 'package:siladesbeng_mobile/services/news_service.dart';
import 'package:siladesbeng_mobile/features/news/news_detail_page.dart';
import 'package:siladesbeng_mobile/features/profile/event_gotong_royong_page.dart';
import 'package:siladesbeng_mobile/features/admin/create_news_page.dart';
import 'package:siladesbeng_mobile/utils/custom_cache_manager.dart';

class NewsPage extends StatefulWidget {
  final String postCategory; // 'Berita' or 'Pengumuman'
  final bool isEmbedded;

  const NewsPage({
    super.key,
    this.postCategory = 'Pengumuman',
    this.isEmbedded = false,
  });

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedCategory = 'Semua';

  final List<String> _categories = [
    'Semua',
    'Pengumuman',
    'Acara / Event',
    'Gotong Royong',
  ];

  List<Map<String, dynamic>> _newsList = [];
  bool _isLoading = true;
  bool _isLoggedIn = false;
  bool _isManager = false;
  final NewsService _newsService = NewsService();

  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? prefs.getString('token');
    final role = (prefs.getString('user_role') ?? '').toLowerCase();
    final isOfficer = role == 'rt' ||
        role == 'rw' ||
        role == 'admin' ||
        role == 'admin_rt' ||
        role == 'admin_rw' ||
        role == 'admin_desa' ||
        role == 'super_admin';

    if (mounted) {
      setState(() {
        _isLoggedIn = token != null && token.isNotEmpty;
        _isManager = _isLoggedIn && isOfficer;
      });
    }

    _fetchNews();
  }

  Future<void> _fetchNews() async {
    setState(() {
      _isLoading = true;
    });

    final data = await _newsService.getNews(
      type: _selectedCategory,
      search: _searchController.text,
      postCategory: widget.postCategory,
    );

    if (!mounted) return;

    if (data.isNotEmpty) {
      final validData = data
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      setState(() {
        _newsList = validData;
        _isLoading = false;
      });
    } else {
      setState(() {
        _newsList = [];
        _isLoading = false;
      });
    }
  }

  Future<void> _handleWriteBerita() async {
    if (!_isManager) {
      final verified = await VerificationGuard.ensureVerified(
        context,
        serviceName: 'Kirim Berita Daerah',
      );
      if (!verified || !mounted) return;
    }

    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const CreateNewsPage(
          initialCategory: 'Berita',
        ),
      ),
    );
    if (res == true) {
      _fetchNews();
    }
  }

  Future<void> _handleOpenWorkspace() async {
    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreateNewsPage(
          initialCategory: widget.postCategory,
          openWorkspaceInitially: true,
        ),
      ),
    );
    if (res == true) {
      _fetchNews();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty || rawDate == '-') return '-';
    try {
      final parsed = DateTime.parse(rawDate);
      return DateFormat('d MMM yyyy').format(parsed);
    } catch (_) {
      return rawDate;
    }
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Pengumuman':
      case 'rapat':
        return Icons.campaign_rounded;
      case 'Acara / Event':
      case 'Event':
      case 'Acara':
      case 'kegiatan_sosial':
        return Icons.festival_rounded;
      case 'Gotong Royong':
      case 'gotong_royong':
        return Icons.volunteer_activism_rounded;
      default:
        return Icons.grid_view_rounded;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Gotong Royong':
      case 'gotong_royong':
        return const Color(0xFF10B981);
      case 'Acara / Event':
      case 'Event':
      case 'Acara':
      case 'kegiatan_sosial':
        return const Color(0xFF8B5CF6);
      case 'Pengumuman':
      case 'rapat':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFF0284C7);
    }
  }

  @override
  Widget build(BuildContext context) {
    List<Map<String, dynamic>> filteredNews = _newsList;
    bool isBerita = widget.postCategory == 'Berita';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: widget.isEmbedded
          ? null
          : AppBar(
              title: Text(
                isBerita ? 'Berita Daerah' : 'Pengumuman',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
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
            ),
      // Hindari tombol dobel pada tab Berita (aksi tulis & kiriman sudah menyatu rapi di atas)
      floatingActionButton: (!_isLoggedIn || isBerita || !_isManager)
          ? null
          : FloatingActionButton.extended(
              heroTag: 'fab_create_pengumuman',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const EventGotongRoyongPage(),
                  ),
                );
                _fetchNews();
              },
              icon: const Icon(
                Icons.campaign_rounded,
                color: Colors.white,
              ),
              label: const Text(
                'Buat Pengumuman',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              backgroundColor: primaryColor,
              elevation: 4,
            ),
      body: RefreshIndicator(
        onRefresh: _fetchNews,
        color: primaryColor,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),

                  // Search bar di posisi paling atas agar alur pencarian alami & lega
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark
                              ? Colors.white12
                              : const Color(0xFFE2E8F0),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.16 : 0.03,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: TextField(
                        controller: _searchController,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        decoration: InputDecoration(
                          hintText: isBerita
                              ? 'Cari berita daerah...'
                              : 'Cari pengumuman desa...',
                          hintStyle: TextStyle(
                            color: isDark
                                ? Colors.white38
                                : const Color(0xFF94A3B8),
                            fontSize: 13.5,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: primaryColor,
                            size: 20,
                          ),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: Colors.grey,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    _fetchNews();
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                        onSubmitted: (value) => _fetchNews(),
                        onChanged: (value) {
                          setState(() {});
                        },
                      ),
                    ),
                  ),

                  // Strip Aksi Ringkas (Tulis Berita & Kiriman Saya) tanpa teks terpotong
                  if (_isLoggedIn && isBerita)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF0F7FF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? Colors.white12
                                : const Color(0xFFDBEAFE),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _handleWriteBerita,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  elevation: 0,
                                ),
                                icon: const Icon(
                                  Icons.edit_note_rounded,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Tulis Berita',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _handleOpenWorkspace,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: isDark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                  foregroundColor: isDark
                                      ? Colors.white
                                      : const Color(0xFF1D4ED8),
                                  side: BorderSide(
                                    color: isDark
                                        ? Colors.white24
                                        : const Color(0xFFBFDBFE),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.folder_outlined,
                                  size: 17,
                                ),
                                label: Text(
                                  _isManager
                                      ? 'Kelola Kiriman'
                                      : 'Kiriman Saya',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  if (_isLoggedIn && !isBerita && _isManager)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final res = await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const CreateNewsPage(
                                  initialCategory: 'Pengumuman',
                                ),
                              ),
                            );
                            if (res == true) _fetchNews();
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                          icon: const Icon(
                            Icons.campaign_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Buat Pengumuman Wilayah',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 12),

                  // Categories (Only for Pengumuman)
                  if (!isBerita)
                    SizedBox(
                      height: 38,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _categories.length,
                        itemBuilder: (context, index) {
                          final category = _categories[index];
                          final isSelected = category == _selectedCategory;
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  setState(() {
                                    _selectedCategory = category;
                                  });
                                  _fetchNews();
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? primaryColor
                                        : (isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.05,
                                                )
                                              : Colors.grey[100]),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: isSelected
                                          ? primaryColor
                                          : (isDark
                                                ? Colors.white12
                                                : Colors.grey.withValues(
                                                    alpha: 0.2,
                                                  )),
                                    ),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: primaryColor.withValues(
                                                alpha: 0.3,
                                              ),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _getCategoryIcon(category),
                                        size: 14,
                                        color: isSelected
                                            ? Colors.white
                                            : (isDark
                                                  ? Colors.white70
                                                  : Colors.grey[700]),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        category,
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.white
                                              : (isDark
                                                    ? Colors.white70
                                                    : Colors.grey[700]),
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                  if (!isBerita) const SizedBox(height: 14),
                ],
              ),
            ),

            // News List
            _isLoading
                ? SliverFillRemaining(
                    child: Center(
                      child: CircularProgressIndicator(color: primaryColor),
                    ),
                  )
                : filteredNews.isEmpty
                ? SliverFillRemaining(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isBerita
                                    ? Icons.newspaper_rounded
                                    : Icons.campaign_outlined,
                                size: 54,
                                color: primaryColor,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              isBerita
                                  ? 'Belum Ada Berita'
                                  : 'Belum Ada Pengumuman',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white70
                                    : Colors.grey[800],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isBerita
                                  ? 'Belum ada berita daerah yang dipublikasikan.'
                                  : 'Belum ada pengumuman yang sesuai dengan filter.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white38
                                    : Colors.grey[500],
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final news = filteredNews[index];
                        return _buildNewsCard(news, isBerita);
                      }, childCount: filteredNews.length),
                    ),
                  ),

            // Bottom padding
            const SliverToBoxAdapter(child: SizedBox(height: 90)),
          ],
        ),
      ),
    );
  }

  Widget _buildNewsCard(Map<String, dynamic> news, bool isBerita) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final String categoryName =
        news['category']?.toString() ?? (isBerita ? 'Berita' : 'Pengumuman');
    final Color badgeColor = isBerita
        ? primaryColor
        : _getCategoryColor(categoryName);
    final String formattedDate = _formatDate(news['date']?.toString());
    final String? description =
        news['desc']?.toString() ??
        news['content']?.toString() ??
        news['description']?.toString();
    final List<dynamic> imagesList =
        (news['images'] is List) ? (news['images'] as List) : [];
    final String thumbUrl = (news['image']?.toString().isNotEmpty ?? false)
        ? news['image'].toString()
        : (imagesList.isNotEmpty ? imagesList.first.toString() : '');
    final bool isCancelled = news['workflow_state']?.toString() == 'cancelled';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.grey.withValues(alpha: 0.15),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            if (news['title'] == 'Tidak ada pengumuman' ||
                news['title'] == 'Belum Ada Berita' ||
                news['title'] == 'Belum Ada Pengumuman') {
              return;
            }
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => NewsDetailPage(newsItem: news),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Image Thumbnail (Framed with inner padding)
                Hero(
                  tag: 'news_img_${news['id'] ?? news['title']}',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        CachedNetworkImage(
                          imageUrl: thumbUrl.startsWith('http://siladesbeng')
                              ? thumbUrl.replaceFirst('http://', 'https://')
                              : thumbUrl,
                          cacheManager: CustomCacheManager(),
                          height: 95,
                          width: 95,
                          fit: BoxFit.cover,
                          memCacheWidth: 500,
                          httpHeaders: const {
                            'Referer': 'https://siladesbeng.inovasia.site/',
                            'User-Agent':
                                'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
                          },
                          placeholder: (ctx, url) =>
                              Container(color: Colors.grey[200]),
                          errorWidget: (ctx, url, err) => Container(
                            height: 95,
                            width: 95,
                            color: primaryColor.withValues(alpha: 0.08),
                            child: Icon(
                              isBerita
                                  ? Icons.newspaper_rounded
                                  : Icons.campaign_rounded,
                              color: primaryColor,
                            ),
                          ),
                        ),
                        if (imagesList.length > 1)
                          Positioned(
                            bottom: 4,
                            right: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${imagesList.length} Foto',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Content (Right)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Category Badge & Date Row
                      Row(
                        children: [
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: (isCancelled
                                        ? Colors.redAccent
                                        : badgeColor)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: (isCancelled
                                          ? Colors.redAccent
                                          : badgeColor)
                                      .withValues(alpha: 0.25),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isCancelled
                                        ? Icons.cancel_outlined
                                        : (isBerita
                                            ? Icons.newspaper_rounded
                                            : _getCategoryIcon(categoryName)),
                                    size: 11,
                                    color: isCancelled
                                        ? Colors.redAccent
                                        : badgeColor,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      isCancelled
                                          ? 'Dibatalkan'
                                          : categoryName,
                                      style: TextStyle(
                                        color: isCancelled
                                            ? Colors.redAccent
                                            : badgeColor,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 10,
                                color: isDark
                                    ? Colors.white38
                                    : Colors.grey[500],
                              ),
                              const SizedBox(width: 3),
                              Text(
                                formattedDate,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.grey[600],
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Title
                      Text(
                        news['title']?.toString() ?? 'Tidak ada judul',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          height: 1.3,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF1E293B),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),

                      // Snippet or Author info
                      if (description != null &&
                          description.trim().isNotEmpty &&
                          description != 'Tidak ada konten.') ...[
                        Text(
                          description.replaceAll('\n', ' ').trim(),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white54
                                : const Color(0xFF64748B),
                            height: 1.35,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Icon(
                              Icons.account_balance_outlined,
                              size: 12,
                              color: primaryColor.withValues(alpha: 0.8),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                news['author']?.toString() ?? 'Pemerintah Desa',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: primaryColor.withValues(alpha: 0.8),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
