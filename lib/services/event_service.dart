import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/api_config.dart';
import 'package:siladesbeng_mobile/services/news_service.dart';

class EventService {
  static String get baseUrl => '${ApiConfig.baseUrl}/api';
  final NewsService _newsService = NewsService();

  Future<Map<String, String>> _getHeaders({bool isJson = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? prefs.getString('token');

    final Map<String, String> headers = {
      'Accept': 'application/json',
    };
    if (isJson) {
      headers['Content-Type'] = 'application/json';
    }

    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    return headers;
  }

  Future<List<dynamic>> getEvents() async {
    final List<dynamic> combined = [];
    final Set<String> seenTitles = {};

    try {
      final headers = await _getHeaders();
      final response = await http
          .get(
            Uri.parse('$baseUrl/events'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        List<dynamic> rawEvents = [];
        if (responseData is Map<String, dynamic> &&
            responseData['data'] is List) {
          rawEvents = responseData['data'];
        } else if (responseData is List) {
          rawEvents = responseData;
        }
        for (final ev in rawEvents) {
          if (ev is Map) {
            combined.add(ev);
            final t = (ev['judul'] ?? '').toString().toLowerCase().trim();
            if (t.isNotEmpty) seenTitles.add(t);
          }
        }
      }
    } catch (_) {}

    // Merge published Pengumuman / Gotong Royong / Event from new Editorial Workflow (/api/news)
    try {
      final newsAnnouncements = await _newsService.getNews(
        postCategory: 'Pengumuman',
      );
      for (final item in newsAnnouncements) {
        if (item is Map) {
          final title = (item['title'] ?? '').toString().trim();
          if (title.isEmpty || seenTitles.contains(title.toLowerCase())) {
            continue;
          }
          seenTitles.add(title.toLowerCase());
          final rawCat = (item['category'] ?? 'Gotong Royong').toString();
          String tipe = 'gotong_royong';
          if (rawCat.toLowerCase().contains('pengumuman') ||
              rawCat.toLowerCase().contains('rapat')) {
            tipe = 'pengumuman';
          } else if (rawCat.toLowerCase().contains('event') ||
              rawCat.toLowerCase().contains('acara')) {
            tipe = 'acara';
          }
          combined.add({
            'id': item['id'],
            'judul': title,
            'tipe': tipe,
            'rw': 'Wilayah Desa',
            'rt': null,
            'koordinator': item['author'] ?? item['publisher'] ?? 'Pengurus Wilayah',
            'jadwal': item['date'] ?? '-',
            'lokasi': item['location'] ?? 'Kecamatan Bengkalis',
            'catatan': item['desc'] ?? '',
            'poster_url': item['image'],
            'jumlah_peserta': item['views_count'] ?? 0,
            'is_joined': false,
            'is_creator': false,
            'workflow_state': item['workflow_state'],
          });
        }
      }
    } catch (_) {}

    return combined;
  }

  /// Create an Announcement / Gotong Royong / Event via the unified /api/content Editorial Workflow
  Future<Map<String, dynamic>> store({
    required String judul,
    required String tipe,
    String? targetScope,
    String? rw,
    String? rt,
    String? koordinator,
    String? jadwal,
    String? lokasi,
    String? catatan,
    List<String>? peralatan,
    String? posterPath,
  }) async {
    try {
      String editorialType = 'Gotong Royong';
      final lowerTipe = tipe.toLowerCase();
      if (lowerTipe.contains('pengumuman') || lowerTipe.contains('rapat')) {
        editorialType = 'Pengumuman';
      } else if (lowerTipe.contains('acara') ||
          lowerTipe.contains('event') ||
          lowerTipe.contains('sosial')) {
        editorialType = 'Event';
      }

      // Build rich description (>= 40 chars required by EditorialService::validateReady)
      final List<String> descParts = [];
      if (catatan != null && catatan.trim().isNotEmpty) {
        descParts.add(catatan.trim());
      } else {
        descParts.add(
          'Kegiatan $editorialType ($judul) diselenggarakan untuk warga lingkungan wilayah setempat.',
        );
      }
      if (jadwal != null && jadwal.trim().isNotEmpty) {
        descParts.add('Jadwal Pelaksanaan: ${jadwal.trim()}.');
      }
      if (koordinator != null && koordinator.trim().isNotEmpty) {
        descParts.add('Koordinator Lapangan: ${koordinator.trim()}.');
      }
      if (targetScope != null && targetScope.trim().isNotEmpty) {
        final scopeDetail = [
          targetScope.trim(),
          if (rw != null && rw.trim().isNotEmpty) rw.trim(),
          if (rt != null && rt.trim().isNotEmpty) rt.trim(),
        ].join(' - ');
        descParts.add('Sasaran Wilayah: $scopeDetail.');
      }
      if (peralatan != null && peralatan.isNotEmpty) {
        descParts.add('Perlengkapan Warga: ${peralatan.join(', ')}.');
      }

      String fullDescription = descParts.join('\n\n');
      if (fullDescription.length < 45) {
        fullDescription =
            '$fullDescription\n Dihimbau kepada seluruh warga terkait untuk berpartisipasi tepat waktu.';
      }

      final String isoToday =
          DateTime.now().add(const Duration(days: 1)).toIso8601String().split('T').first;

      final result = await _newsService.createNews(
        title: judul.trim(),
        type: editorialType,
        category: 'Pengumuman',
        description: fullDescription,
        location: (lokasi != null && lokasi.trim().isNotEmpty)
            ? lokasi.trim()
            : 'Balai / Pos Lingkungan Wilayah',
        eventDate: isoToday,
        imagePath: posterPath,
      );

      if (result['success'] == true) {
        return {
          'status': 'success',
          'message': result['message'] ?? 'Pengumuman berhasil diterbitkan.',
          'data': result,
        };
      } else {
        return {
          'status': 'error',
          'message': result['message'] ?? 'Gagal menerbitkan pengumuman.',
        };
      }
    } catch (e) {
      return {
        'status': 'error',
        'message': 'Terjadi kesalahan: $e',
      };
    }
  }

  Future<Map<String, dynamic>> toggleJoin(int eventId) async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$baseUrl/events/$eventId/join'),
        headers: headers,
      );

      final responseData = json.decode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'status': 'success',
          'joined': responseData['joined'] ?? false,
          'jumlah_peserta': responseData['jumlah_peserta'] ?? 0,
          'message': responseData['message'] ?? '',
        };
      } else {
        return {
          'status': 'error',
          'message':
              responseData['message'] ?? 'Gagal mengubah status kehadiran',
        };
      }
    } catch (e) {
      return {
        'status': 'error',
        'message': 'Terjadi kesalahan: $e',
      };
    }
  }
}
