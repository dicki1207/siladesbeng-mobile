import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/api_config.dart';

class NewsService {
  static String get baseUrl => '${ApiConfig.baseUrl}/api';

  Future<Map<String, String>> _getHeaders({String? editorialToken}) async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? prefs.getString('token');

    final Map<String, String> headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };

    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    if (editorialToken != null && editorialToken.isNotEmpty) {
      headers['X-Editorial-Token'] = editorialToken;
    }

    return headers;
  }

  String _replaceLocalhost(String? url) {
    if (url == null || url.isEmpty) return '';
    String fixedUrl = url.trim();

    if (fixedUrl.startsWith('http://siladesbeng.inovasia.site')) {
      fixedUrl = fixedUrl.replaceFirst('http://', 'https://');
    }

    fixedUrl = fixedUrl.replaceAll('http://localhost:8000', ApiConfig.baseUrl);
    fixedUrl = fixedUrl.replaceAll('http://localhost', ApiConfig.baseUrl);
    fixedUrl = fixedUrl.replaceAll('http://127.0.0.1:8000', ApiConfig.baseUrl);
    fixedUrl = fixedUrl.replaceAll('http://127.0.0.1', ApiConfig.baseUrl);
    fixedUrl = fixedUrl.replaceAll('http://10.0.2.2:8000', ApiConfig.baseUrl);
    fixedUrl = fixedUrl.replaceAll('http://10.0.2.2', ApiConfig.baseUrl);

    if (!fixedUrl.startsWith('http')) {
      final clean = fixedUrl.startsWith('/') ? fixedUrl.substring(1) : fixedUrl;
      return '${ApiConfig.baseUrl}/$clean';
    }

    return fixedUrl;
  }

  Map<String, dynamic> _normalizeNewsMap(Map<String, dynamic> item) {
    List<String> normalizedImages = [];
    if (item['images'] is List) {
      for (final rawImg in (item['images'] as List)) {
        if (rawImg is String && rawImg.trim().isNotEmpty) {
          normalizedImages.add(_replaceLocalhost(rawImg));
        } else if (rawImg is Map && rawImg['url'] != null) {
          normalizedImages.add(_replaceLocalhost(rawImg['url'].toString()));
        }
      }
      item['images'] = normalizedImages;
    }

    if (item['image'] != null && item['image'].toString().trim().isNotEmpty) {
      item['image'] = _replaceLocalhost(item['image'].toString());
    } else if (normalizedImages.isNotEmpty) {
      item['image'] = normalizedImages.first;
    }

    if (item['cover'] != null && item['cover'].toString().trim().isNotEmpty) {
      item['cover'] = _replaceLocalhost(item['cover'].toString());
      if (item['image'] == null || item['image'].toString().isEmpty) {
        item['image'] = item['cover'];
      }
    }

    return item;
  }

  List<dynamic> _fixImageUrls(List<dynamic> items) {
    return items.map((item) {
      if (item is Map) {
        return _normalizeNewsMap(Map<String, dynamic>.from(item));
      }
      return item;
    }).toList();
  }

  /// Get all news/announcements with optional filters
  Future<List<dynamic>> getNews({
    String? type,
    String? search,
    String? postCategory,
  }) async {
    try {
      final headers = await _getHeaders();

      List<String> queryParams = [];
      if (type != null && type != 'Semua') {
        queryParams.add('type=${Uri.encodeQueryComponent(type)}');
      }
      if (search != null && search.isNotEmpty) {
        queryParams.add('search=${Uri.encodeQueryComponent(search)}');
      }
      if (postCategory != null && postCategory.isNotEmpty) {
        queryParams.add('post_category=${Uri.encodeQueryComponent(postCategory)}');
      }

      String queryString =
          queryParams.isNotEmpty ? '?${queryParams.join('&')}' : '';

      final response = await http
          .get(
            Uri.parse('$baseUrl/news$queryString'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final items = data['data'] ?? [];
        return _fixImageUrls(items as List<dynamic>);
      }
      return [];
    } catch (e) {
      debugPrint('Error fetching news: $e');
      return [];
    }
  }

  /// Get specific news detail
  Future<Map<String, dynamic>?> getNewsDetail(int id) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/news/$id'),
        headers: headers,
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final item = data['data'];
        if (item is Map) {
          return _normalizeNewsMap(Map<String, dynamic>.from(item));
        }
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Fetch list of items in Editorial Workspace (/api/content)
  /// For Citizens: "Kiriman Saya"
  /// For Admin RT/RW/Desa: "Ruang Kelola Kabar"
  Future<Map<String, dynamic>> getWorkspaceItems({
    String? search,
    String? state,
    int page = 1,
  }) async {
    try {
      final headers = await _getHeaders();
      final List<String> params = ['page=$page'];
      if (search != null && search.trim().isNotEmpty) {
        params.add('search=${Uri.encodeQueryComponent(search.trim())}');
      }
      if (state != null && state.trim().isNotEmpty) {
        params.add('state=${Uri.encodeQueryComponent(state.trim())}');
      }
      final response = await http
          .get(
            Uri.parse('$baseUrl/content?${params.join('&')}'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final body = json.decode(response.body);
        if (body is Map<String, dynamic>) {
          return {
            'success': true,
            'items': body['items'] ?? [],
            'total': body['total'] ?? 0,
            'current_page': body['current_page'] ?? 1,
            'last_page': body['last_page'] ?? 1,
          };
        }
      }
      return {'success': false, 'items': []};
    } catch (e) {
      debugPrint('Error getWorkspaceItems: $e');
      return {'success': false, 'items': []};
    }
  }

  /// Fetch detailed workspace state for a specific announcement (/api/content/{id}/state)
  Future<Map<String, dynamic>?> getWorkspaceItemState(
    int id, {
    String? editorialToken,
  }) async {
    try {
      final headers = await _getHeaders(editorialToken: editorialToken);
      final response = await http
          .get(
            Uri.parse('$baseUrl/content/$id/state'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map) {
          final map = Map<String, dynamic>.from(data);
          if (map['images'] is List) {
            map['images'] = (map['images'] as List).map((img) {
              if (img is Map) {
                final m = Map<String, dynamic>.from(img);
                if (m['url'] != null) {
                  m['url'] = _replaceLocalhost(m['url'].toString());
                }
                return m;
              }
              return img;
            }).toList();
          }
          if (map['cover'] != null) {
            map['cover'] = _replaceLocalhost(map['cover'].toString());
          }
          return map;
        }
      }
      return null;
    } catch (e) {
      debugPrint('Error getWorkspaceItemState: $e');
      return null;
    }
  }

  /// Claim editing lease on an announcement (/api/content/{id}/claim)
  Future<Map<String, dynamic>> claimWorkspaceItem(int id) async {
    try {
      final headers = await _getHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/content/$id/claim'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 12));

      final body = json.decode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {
          'success': true,
          'token': body['token']?.toString() ?? '',
          'revision': body['revision'] is int
              ? body['revision']
              : int.tryParse(body['revision']?.toString() ?? '0') ?? 0,
        };
      }
      return {
        'success': false,
        'message': body['message']?.toString() ??
            'Kiriman sedang ditangani pengelola lain.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengklaim hak edit: $e'};
    }
  }

  /// Perform an editorial action (/api/content/{id}/action)
  /// Actions: 'save', 'heartbeat', 'release', 'submit', 'publish', 'reject', 'cancel', 'remove_image'
  Future<Map<String, dynamic>> performWorkspaceAction(
    int id, {
    required String token,
    required int revision,
    required String action,
    Map<String, dynamic>? extraData,
  }) async {
    try {
      final headers = await _getHeaders(editorialToken: token);
      final payload = <String, dynamic>{
        'token': token,
        'revision': revision,
        'action': action,
        if (extraData != null) ...extraData,
      };

      final response = await http
          .post(
            Uri.parse('$baseUrl/content/$id/action'),
            headers: headers,
            body: json.encode(payload),
          )
          .timeout(const Duration(seconds: 15));

      final decoded = json.decode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return {
          'success': true,
          'data': decoded is Map ? Map<String, dynamic>.from(decoded) : {},
        };
      }

      String errorMsg = decoded['message']?.toString() ?? 'Aksi gagal diproses.';
      if (decoded is Map && decoded['errors'] is Map) {
        final errorsMap = decoded['errors'] as Map;
        if (errorsMap.isNotEmpty) {
          final firstVal = errorsMap.values.first;
          if (firstVal is List && firstVal.isNotEmpty) {
            errorMsg = firstVal.first.toString();
          }
        }
      }
      return {'success': false, 'message': errorMsg};
    } catch (e) {
      return {'success': false, 'message': 'Terjadi kendala jaringan: $e'};
    }
  }

  /// Upload 1 to 8 images to an editorial item (/api/content/{id}/images)
  Future<Map<String, dynamic>> uploadWorkspaceImages(
    int id, {
    required String token,
    required int revision,
    required List<String> imagePaths,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final authToken =
          prefs.getString('auth_token') ?? prefs.getString('token');

      final uri = Uri.parse('$baseUrl/content/$id/images');
      final request = http.MultipartRequest('POST', uri);
      request.headers['Accept'] = 'application/json';
      request.headers['X-Editorial-Token'] = token;
      if (authToken != null && authToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $authToken';
      }

      request.fields['token'] = token;
      request.fields['revision'] = revision.toString();

      int addedCount = 0;
      for (final path in imagePaths.take(8)) {
        if (path.trim().isEmpty) continue;
        final file = File(path);
        if (await file.exists()) {
          request.files.add(
            await http.MultipartFile.fromPath('images[]', path),
          );
          addedCount++;
        }
      }

      if (addedCount == 0) {
        return {'success': true, 'revision': revision};
      }

      final streamed =
          await request.send().timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamed);
      final decoded = json.decode(response.body);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final newRev = decoded is Map && decoded['revision'] != null
            ? (int.tryParse(decoded['revision'].toString()) ?? (revision + 1))
            : (revision + 1);
        return {
          'success': true,
          'revision': newRev,
          'data': decoded,
        };
      }

      return {
        'success': false,
        'message': (decoded is Map ? decoded['message']?.toString() : null) ??
            'Gagal mengunggah foto dokumentasi.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal mengunggah foto: $e'};
    }
  }

  /// AI writing assistant (/api/content/ai)
  /// mode: 'compose' (buat judul & cerita dari poin fakta) or 'correct' (perbaiki ejaan)
  Future<Map<String, dynamic>> assistWithAi({
    required String mode,
    required String category,
    String? title,
    String? description,
    String? facts,
    String? location,
    String? eventDate,
  }) async {
    try {
      final headers = await _getHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/content/ai'),
            headers: headers,
            body: json.encode({
              'mode': mode,
              'category': category == 'Pengumuman' ? 'Pengumuman' : 'Berita',
              'title': title ?? '',
              'description': description ?? '',
              'facts': facts ?? '',
              'location': location ?? '',
              if (eventDate != null && eventDate.trim().isNotEmpty)
                'event_date': eventDate.trim(),
            }),
          )
          .timeout(const Duration(seconds: 32));

      final decoded = json.decode(response.body);
      if (response.statusCode == 200 && decoded is Map) {
        return {
          'success': true,
          'title': decoded['title']?.toString() ?? '',
          'description': decoded['description']?.toString() ?? '',
          'questions': decoded['questions'] is List
              ? List<String>.from(
                  (decoded['questions'] as List).map((e) => e.toString()),
                )
              : <String>[],
        };
      }

      return {
        'success': false,
        'message': (decoded is Map ? decoded['message']?.toString() : null) ??
            'Bantuan AI sedang tidak tersedia. Silakan lanjutkan menulis manual.',
      };
    } catch (e) {
      return {
        'success': false,
        'message':
            'Bantuan AI belum tersedia saat ini. Anda tetap dapat menulis secara manual.',
      };
    }
  }

  /// Create or update news / announcement via the new /api/content Editorial Workflow
  Future<Map<String, dynamic>> createNews({
    required String title,
    required String type,
    required String description,
    String category = 'Berita',
    String? location,
    String? eventDate,
    String? imagePath,
    List<String>? imagePaths,
    int? existingId,
    int? contributionTo,
    int? targetAudienceId,
    String? scheduledAt,
    String? endsAt,
    bool saveAsDraft = false,
  }) async {
    try {
      final headers = await _getHeaders();
      final String postCategory =
          (category == 'Pengumuman' || type == 'Pengumuman')
              ? 'Pengumuman'
              : 'Berita';

      // Map UI activity type to backend valid enum: ['Event', 'Pengumuman', 'Gotong Royong']
      String normalizedType = 'Event';
      final lowerType = type.toLowerCase();
      if (lowerType.contains('gotong')) {
        normalizedType = 'Gotong Royong';
      } else if (lowerType.contains('pengumuman') || lowerType.contains('rapat')) {
        normalizedType = 'Pengumuman';
      } else {
        normalizedType = 'Event';
      }

      int? announcementId = existingId;

      // Step 1: Create draft if no existingId
      if (announcementId == null) {
        final createRes = await http
            .post(
              Uri.parse('$baseUrl/content'),
              headers: headers,
              body: json.encode({
                'category': postCategory,
                if (contributionTo != null) 'contribution_to': contributionTo,
              }),
            )
            .timeout(const Duration(seconds: 15));

        final createData = json.decode(createRes.body);
        if (createRes.statusCode != 200 && createRes.statusCode != 201) {
          return {
            'success': false,
            'message': createData['message']?.toString() ??
                'Gagal membuat draf kiriman (pastikan akun sudah terverifikasi).',
          };
        }
        announcementId = int.tryParse(createData['id']?.toString() ?? '');
        if (announcementId == null) {
          return {
            'success': false,
            'message': 'ID kiriman tidak valid dari server.',
          };
        }
      }

      // Step 2: Claim edit lease
      final claimRes = await claimWorkspaceItem(announcementId);
      if (claimRes['success'] != true) {
        return {
          'success': false,
          'message':
              claimRes['message']?.toString() ?? 'Gagal mengunci sesi editor.',
        };
      }

      final String editToken = claimRes['token'] as String;
      int revision = claimRes['revision'] as int;

      // Fetch state to inspect targets & permissions
      final stateData = await getWorkspaceItemState(
        announcementId,
        editorialToken: editToken,
      );
      final bool canPublish = stateData?['can_publish'] == true;
      int? resolvedTargetId = targetAudienceId;
      if (postCategory == 'Pengumuman' && resolvedTargetId == null) {
        final targets = stateData?['targets'];
        if (targets is List && targets.isNotEmpty && targets.first is Map) {
          resolvedTargetId =
              int.tryParse(targets.first['id']?.toString() ?? '');
        }
      }

      // Step 3: Upload photos if provided
      final List<String> allImages = [
        if (imagePaths != null) ...imagePaths,
        if (imagePath != null &&
            imagePath.isNotEmpty &&
            (imagePaths == null || !imagePaths.contains(imagePath)))
          imagePath,
      ];

      if (allImages.isNotEmpty) {
        final imgRes = await uploadWorkspaceImages(
          announcementId,
          token: editToken,
          revision: revision,
          imagePaths: allImages,
        );
        if (imgRes['success'] != true) {
          await performWorkspaceAction(
            announcementId,
            token: editToken,
            revision: revision,
            action: 'release',
          );
          return {
            'success': false,
            'message':
                imgRes['message']?.toString() ?? 'Gagal mengunggah foto.',
          };
        }
        revision = imgRes['revision'] as int;
      }

      // Step 4: Save content fields
      final String effectiveDate =
          (eventDate != null && eventDate.trim().isNotEmpty)
              ? eventDate.trim()
              : DateTime.now().toIso8601String().split('T').first;
      final String effectiveLocation =
          (location != null && location.trim().isNotEmpty)
              ? location.trim()
              : 'Kecamatan Bengkalis';

      final saveRes = await performWorkspaceAction(
        announcementId,
        token: editToken,
        revision: revision,
        action: 'save',
        extraData: {
          'title': title.trim(),
          'description': description.trim(),
          'type': normalizedType,
          'location': effectiveLocation,
          'event_date': effectiveDate,
          if (postCategory == 'Pengumuman' && resolvedTargetId != null)
            'target_audience_id': resolvedTargetId,
          if (scheduledAt != null && scheduledAt.trim().isNotEmpty)
            'scheduled_at': scheduledAt.trim(),
          if (endsAt != null && endsAt.trim().isNotEmpty)
            'ends_at': endsAt.trim(),
        },
      );

      if (saveRes['success'] != true) {
        await performWorkspaceAction(
          announcementId,
          token: editToken,
          revision: revision,
          action: 'release',
        );
        return {
          'success': false,
          'message':
              saveRes['message']?.toString() ?? 'Gagal menyimpan isi naskah.',
        };
      }

      final savedPayload = saveRes['data'] as Map<String, dynamic>? ?? {};
      revision = int.tryParse(savedPayload['revision']?.toString() ?? '') ??
          (revision + 1);

      // Step 5: If user only wants to save draft, release lock and return
      if (saveAsDraft) {
        await performWorkspaceAction(
          announcementId,
          token: editToken,
          revision: revision,
          action: 'release',
        );
        return {
          'success': true,
          'id': announcementId,
          'workflow_state': 'draft',
          'message': 'Draf berhasil disimpan. Anda dapat melanjutkannya kapan saja.',
        };
      }

      // Step 6: Publish directly (for Managers) or Submit for review (for Citizens / RT->RW)
      final String finalAction = canPublish ? 'publish' : 'submit';
      final finalRes = await performWorkspaceAction(
        announcementId,
        token: editToken,
        revision: revision,
        action: finalAction,
      );

      if (finalRes['success'] == true) {
        final finalData = finalRes['data'] as Map<String, dynamic>? ?? {};
        final state =
            finalData['state']?.toString() ?? (canPublish ? 'published' : 'pending');
        return {
          'success': true,
          'id': announcementId,
          'workflow_state': state,
          'message': state == 'published'
              ? 'Kabar berhasil diterbitkan dan langsung tayang untuk warga!'
              : (state == 'scheduled'
                  ? 'Kabar berhasil dijadwalkan untuk terbit!'
                  : 'Kiriman berhasil dikirim ke Admin Wilayah untuk ditinjau!'),
        };
      } else {
        // If publish failed because RT targeted parent RW (403 on publish), fallback to submit
        if (canPublish) {
          final fallbackSubmit = await performWorkspaceAction(
            announcementId,
            token: editToken,
            revision: revision,
            action: 'submit',
          );
          if (fallbackSubmit['success'] == true) {
            return {
              'success': true,
              'id': announcementId,
              'workflow_state': 'pending',
              'message':
                  'Pengumuman lintas wilayah telah diajukan ke pengelola RW/Desa untuk disetujui.',
            };
          }
        }
        await performWorkspaceAction(
          announcementId,
          token: editToken,
          revision: revision,
          action: 'release',
        );
        return {
          'success': false,
          'message': finalRes['message']?.toString() ??
              'Gagal menyelesaikan pengiriman naskah.',
        };
      }
    } catch (e) {
      debugPrint('Error createNews workflow: $e');
      return {
        'success': false,
        'message': 'Terjadi kesalahan koneksi atau sistem: $e',
      };
    }
  }
}
