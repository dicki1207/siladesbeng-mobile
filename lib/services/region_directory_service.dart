import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:siladesbeng_mobile/core/api_config.dart';

class RegionDirectoryService {
  Future<Map<String, dynamic>?> getHierarchy() async {
    // 1. Endpoint hirarki resmi Kecamatan Bengkalis
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/api/region-hierarchy'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'success' && data['data'] != null) {
          return data['data'];
        }
      }
    } catch (_) {}

    // 2. Fallback ke endpoint /api/kemitraan/regions yang juga live di backend
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/api/kemitraan/regions'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final resData = json.decode(response.body);
        if (resData['status'] == 'success' && resData['data'] is List) {
          final List rawList = resData['data'];
          final List<Map<String, dynamic>> kecamatans = [];

          for (var item in rawList) {
            final children = item['children'] as List? ?? [];
            final desas = children
                .map(
                  (d) => {
                    'id': d['id'],
                    'name': d['name'] ?? '',
                    'type': d['type'] ?? 'desa',
                    'parent_id': item['id'],
                  },
                )
                .toList();

            kecamatans.add({
              'id': item['id'],
              'name': item['name'] ?? '',
              'type': item['type'] ?? 'kecamatan',
              'desas': desas,
            });
          }

          return {
            'kabupaten': {
              'id': 0,
              'name': 'Pemerintah Kabupaten Bengkalis',
              'type': 'kabupaten',
            },
            'kecamatans': kecamatans,
          };
        }
      }
    } catch (_) {}

    return null;
  }

  /// Mengambil data asli profil dan struktur perangkat wilayah dari backend.
  /// Tidak menghasilkan aparatur atau kontak fiktif jika server belum memiliki data.
  Future<Map<String, dynamic>?> getProfile(int regionId) async {
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/api/region-profile/$regionId'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'success' && data['data'] != null) {
          return Map<String, dynamic>.from(data['data'] as Map);
        }
      }
    } catch (_) {}

    return null;
  }
}
