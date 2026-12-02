import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:siladesbeng_mobile/core/api_config.dart';

class RentalService {
  static const String baseUrl = '${ApiConfig.baseUrl}/api';

  Future<Map<String, String>> _getHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_token') ?? prefs.getString('token');

    final Map<String, String> headers = {
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };

    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    return headers;
  }

  String _extractErrorMessage(dynamic responseData, String fallback) {
    if (responseData is Map) {
      final dynamic errors = responseData['errors'];
      if (errors is Map) {
        for (final entry in errors.values) {
          if (entry is List && entry.isNotEmpty) {
            final msg = entry.first?.toString().trim() ?? '';
            if (msg.isNotEmpty) return msg;
          } else if (entry != null && entry.toString().trim().isNotEmpty) {
            return entry.toString().trim();
          }
        }
      }
      final msg = responseData['message']?.toString().trim() ?? '';
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }

  String _replaceLocalhost(String? url) {
    if (url == null || url.isEmpty) return '';
    String fixedUrl = url;
    
    // Fix HTTP to HTTPS for release builds (Android blocks cleartext HTTP)
    if (fixedUrl.startsWith('http://siladesbeng.inovasia.site')) {
      fixedUrl = fixedUrl.replaceFirst('http://', 'https://');
    }

    // Replace all localhost variants with the actual server IP
    fixedUrl = fixedUrl.replaceAll('http://localhost:8000', 'https://siladesbeng.inovasia.site');
    fixedUrl = fixedUrl.replaceAll('http://localhost', 'https://siladesbeng.inovasia.site');
    fixedUrl = fixedUrl.replaceAll('http://127.0.0.1:8000', 'https://siladesbeng.inovasia.site');
    fixedUrl = fixedUrl.replaceAll('http://127.0.0.1', 'https://siladesbeng.inovasia.site');
    fixedUrl = fixedUrl.replaceAll('http://10.0.2.2:8000', 'https://siladesbeng.inovasia.site');
    fixedUrl = fixedUrl.replaceAll('http://10.0.2.2', 'https://siladesbeng.inovasia.site');

    // Fallback: if it's just a relative path, prepend baseUrl (removing /api)
    if (!fixedUrl.startsWith('http')) {
      return 'https://siladesbeng.inovasia.site/$fixedUrl';
    }
    
    return fixedUrl;
  }

  List<dynamic> _fixImageUrls(List<dynamic> items) {
    return items.map((item) {
      if (item is Map<String, dynamic>) {
        if (item.containsKey('image') && item['image'] != null) {
          item['image'] = _replaceLocalhost(item['image'] as String?);
        }
        if (item.containsKey('image_2') && item['image_2'] != null) {
          item['image_2'] = _replaceLocalhost(item['image_2'] as String?);
        }
        if (item.containsKey('image_3') && item['image_3'] != null) {
          item['image_3'] = _replaceLocalhost(item['image_3'] as String?);
        }
      }
      return item;
    }).toList();
  }

  // ─── SEWA ALAT ───

  /// List semua alat sewa
  Future<List<dynamic>> getRentalItems() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/rental/items'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final items = data['data'] ?? [];
        return _fixImageUrls(items as List<dynamic>);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Detail alat sewa
  Future<Map<String, dynamic>> getRentalItemDetail(int id) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/rental/items/$id'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final itemData = data['data'] as Map<String, dynamic>;
        
        if (itemData.containsKey('image') && itemData['image'] != null) {
          itemData['image'] = _replaceLocalhost(itemData['image'] as String?);
        }
        if (itemData.containsKey('image_2') && itemData['image_2'] != null) {
          itemData['image_2'] = _replaceLocalhost(itemData['image_2'] as String?);
        }
        if (itemData.containsKey('image_3') && itemData['image_3'] != null) {
          itemData['image_3'] = _replaceLocalhost(itemData['image_3'] as String?);
        }

        return {'status': 'success', 'data': itemData};
      }
      return {'status': 'error', 'message': 'Gagal mengambil detail'};
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Booking alat sewa
  Future<Map<String, dynamic>> bookRentalItem({
    required int barangId,
    required int quantity,
    required String startDate,
    required String endDate,
    required String recipientName,
    String? deliveryAddress,
    required String paymentMethod,
    String? rentalPurpose,
    String? deliveryMethod,
    String? paymentProofPath,
    bool sopAccepted = true,
  }) async {
    try {
      final headers = await _getHeaders();
      final String resolvedDeliveryMethod =
          deliveryMethod == 'jemput' ? 'jemput' : 'antar';
      final String resolvedAddress =
          (deliveryAddress ?? '').trim().isNotEmpty
          ? deliveryAddress!.trim()
          : 'Ambil Mandiri di Kantor BUMDes';
      final String resolvedPurpose =
          (rentalPurpose ?? '').trim().isNotEmpty
          ? rentalPurpose!.trim()
          : 'Keperluan penyewaan alat warga';
      late final http.Response response;

      if (paymentProofPath != null && paymentProofPath.isNotEmpty) {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse('$baseUrl/rental/booking'),
        );
        headers.forEach((key, value) {
          if (key.toLowerCase() != 'content-type') {
            request.headers[key] = value;
          }
        });
        request.fields['barang_id'] = barangId.toString();
        request.fields['quantity'] = quantity.toString();
        request.fields['start_date'] = startDate;
        request.fields['end_date'] = endDate;
        request.fields['recipient_name'] = recipientName.trim();
        request.fields['delivery_address'] = resolvedAddress;
        request.fields['payment_method'] = paymentMethod;
        request.fields['rental_purpose'] = resolvedPurpose;
        request.fields['delivery_method'] = resolvedDeliveryMethod;
        request.fields['sop_accepted'] = sopAccepted ? '1' : '0';
        request.files.add(
          await http.MultipartFile.fromPath('payment_proof', paymentProofPath),
        );
        final streamed = await request
            .send()
            .timeout(const Duration(seconds: 15));
        response = await http.Response.fromStream(streamed);
      } else {
        final body = json.encode({
          'barang_id': barangId,
          'quantity': quantity,
          'start_date': startDate,
          'end_date': endDate,
          'recipient_name': recipientName.trim(),
          'delivery_address': resolvedAddress,
          'payment_method': paymentMethod,
          'rental_purpose': resolvedPurpose,
          'delivery_method': resolvedDeliveryMethod,
          'sop_accepted': sopAccepted,
        });

        response = await http
            .post(
              Uri.parse('$baseUrl/rental/booking'),
              headers: headers,
              body: body,
            )
            .timeout(const Duration(seconds: 10));
      }

      final responseData = json.decode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'status': 'success',
          'message': responseData['message'] ?? 'Booking berhasil.',
          'data': responseData['data'],
        };
      } else {
        return {
          'status': 'error',
          'message': _extractErrorMessage(
            responseData,
            'Gagal membuat booking.',
          ),
        };
      }
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Booking paket alat sewa (mengirim array items: [{barang_id, quantity}])
  Future<Map<String, dynamic>> bookPackage({
    required List<Map<String, dynamic>> items,
    required String startDate,
    required String endDate,
    required String recipientName,
    String? deliveryAddress,
    String? paymentMethod,
    String? rentalPurpose,
    String? deliveryMethod,
    String? paymentProofPath,
    bool sopAccepted = true,
  }) async {
    try {
      final headers = await _getHeaders();
      final String resolvedDeliveryMethod =
          deliveryMethod == 'jemput' ? 'jemput' : 'antar';
      final String resolvedAddress =
          (deliveryAddress ?? '').trim().isNotEmpty
          ? deliveryAddress!.trim()
          : 'Ambil Mandiri di Kantor BUMDes';
      final String resolvedPurpose =
          (rentalPurpose ?? '').trim().isNotEmpty
          ? rentalPurpose!.trim()
          : 'Keperluan penyewaan paket alat warga';
      final List<Map<String, int>> sanitizedItems = items
          .map(
            (e) => {
              'barang_id': int.tryParse(e['barang_id'].toString()) ?? 0,
              'quantity': int.tryParse(e['quantity'].toString()) ?? 1,
            },
          )
          .where((e) => e['barang_id']! > 0 && e['quantity']! > 0)
          .toList();
      late final http.Response response;

      if (paymentProofPath != null && paymentProofPath.isNotEmpty) {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse('$baseUrl/rental/booking-package'),
        );
        headers.forEach((key, value) {
          if (key.toLowerCase() != 'content-type') {
            request.headers[key] = value;
          }
        });
        for (int i = 0; i < sanitizedItems.length; i++) {
          request.fields['items[$i][barang_id]'] =
              sanitizedItems[i]['barang_id'].toString();
          request.fields['items[$i][quantity]'] =
              sanitizedItems[i]['quantity'].toString();
        }
        request.fields['start_date'] = startDate;
        request.fields['end_date'] = endDate;
        request.fields['recipient_name'] = recipientName.trim();
        request.fields['delivery_address'] = resolvedAddress;
        request.fields['payment_method'] = paymentMethod ?? 'tunai';
        request.fields['rental_purpose'] = resolvedPurpose;
        request.fields['delivery_method'] = resolvedDeliveryMethod;
        request.fields['sop_accepted'] = sopAccepted ? '1' : '0';
        request.files.add(
          await http.MultipartFile.fromPath('payment_proof', paymentProofPath),
        );
        final streamed = await request
            .send()
            .timeout(const Duration(seconds: 15));
        response = await http.Response.fromStream(streamed);
      } else {
        final body = json.encode({
          'items': sanitizedItems,
          'start_date': startDate,
          'end_date': endDate,
          'recipient_name': recipientName.trim(),
          'delivery_address': resolvedAddress,
          'payment_method': paymentMethod ?? 'tunai',
          'rental_purpose': resolvedPurpose,
          'delivery_method': resolvedDeliveryMethod,
          'sop_accepted': sopAccepted,
        });

        response = await http
            .post(
              Uri.parse('$baseUrl/rental/booking-package'),
              headers: headers,
              body: body,
            )
            .timeout(const Duration(seconds: 10));
      }

      final responseData = json.decode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'status': 'success',
          'message': responseData['message'] ?? 'Booking paket berhasil.',
          'data': responseData['data'],
        };
      } else {
        return {
          'status': 'error',
          'message': _extractErrorMessage(
            responseData,
            'Gagal membuat booking paket.',
          ),
        };
      }
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Riwayat booking alat sewa
  Future<List<dynamic>> getMyRentalBookings() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/rental/my-bookings'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['data'] ?? [];
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ─── SEWA KENDARAAN ───

  /// List semua kendaraan
  Future<List<dynamic>> getMobilItems() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/mobil'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final items = data['data'] ?? [];
        return _fixImageUrls(items as List<dynamic>);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Detail kendaraan
  Future<Map<String, dynamic>> getMobilDetail(int id) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/mobil/$id'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return {'status': 'success', 'data': data['data']};
      }
      return {'status': 'error', 'message': 'Gagal mengambil detail'};
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Booking kendaraan
  Future<Map<String, dynamic>> bookMobil({
    required int mobilId,
    required String startDate,
    required String endDate,
    required String recipientName,
    String? deliveryAddress,
    required String paymentMethod,
    String? rentalPurpose,
    String? deliveryMethod,
    bool denganSupir = false,
    double? distanceKm,
    String? paymentProofPath,
  }) async {
    try {
      final headers = await _getHeaders();
      late final http.Response response;

      if (paymentProofPath != null && paymentProofPath.isNotEmpty) {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse('$baseUrl/mobil/booking'),
        );
        headers.forEach((key, value) {
          if (key.toLowerCase() != 'content-type') {
            request.headers[key] = value;
          }
        });
        request.fields['mobil_id'] = mobilId.toString();
        request.fields['start_date'] = startDate;
        request.fields['end_date'] = endDate;
        request.fields['recipient_name'] = recipientName;
        if (deliveryAddress != null) {
          request.fields['delivery_address'] = deliveryAddress;
        }
        request.fields['payment_method'] = paymentMethod;
        if (rentalPurpose != null) {
          request.fields['rental_purpose'] = rentalPurpose;
        }
        if (deliveryMethod != null) {
          request.fields['delivery_method'] = deliveryMethod;
        }
        request.fields['dengan_supir'] = denganSupir ? '1' : '0';
        if (distanceKm != null) {
          request.fields['distance_km'] = distanceKm.toString();
        }
        request.files.add(
          await http.MultipartFile.fromPath('payment_proof', paymentProofPath),
        );
        final streamed = await request
            .send()
            .timeout(const Duration(seconds: 15));
        response = await http.Response.fromStream(streamed);
      } else {
        final body = json.encode({
          'mobil_id': mobilId,
          'start_date': startDate,
          'end_date': endDate,
          'recipient_name': recipientName,
          'delivery_address': deliveryAddress,
          'payment_method': paymentMethod,
          'rental_purpose': rentalPurpose,
          'delivery_method': deliveryMethod,
          'dengan_supir': denganSupir,
          'distance_km': distanceKm,
        });

        response = await http
            .post(
              Uri.parse('$baseUrl/mobil/booking'),
              headers: headers,
              body: body,
            )
            .timeout(const Duration(seconds: 10));
      }

      final responseData = json.decode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'status': 'success',
          'message': responseData['message'] ?? 'Booking berhasil.',
          'data': responseData['data'],
        };
      } else {
        return {
          'status': 'error',
          'message': _extractErrorMessage(
            responseData,
            'Gagal membuat booking.',
          ),
        };
      }
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Riwayat booking kendaraan
  Future<List<dynamic>> getMyMobilBookings() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/mobil/my-bookings'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['data'] ?? [];
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ─── SEWA FASILITAS ───

  /// List semua fasilitas
  Future<List<dynamic>> getFasilitasItems() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/fasilitas'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final items = data['data'] ?? [];
        return _fixImageUrls(items as List<dynamic>);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Detail fasilitas
  Future<Map<String, dynamic>> getFasilitasDetail(int id) async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/fasilitas/$id'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return {'status': 'success', 'data': data['data']};
      }
      return {'status': 'error', 'message': 'Gagal mengambil detail'};
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Booking fasilitas
  Future<Map<String, dynamic>> bookFasilitas({
    required int fasilitasId,
    required String startDate,
    required String endDate,
    String? recipientName,
    String? deliveryAddress,
    String? rentalPurpose,
    String jenisAcara = 'sosial',
    bool butuhGudang = false,
    int quantity = 1,
    String? deliveryMethod,
    String? paymentMethod,
    bool denganSupir = false,
    String? paymentProofPath,
    String? suratPengantarPath,
  }) async {
    try {
      final headers = await _getHeaders();
      late final http.Response response;
      final bool hasFiles =
          (paymentProofPath != null && paymentProofPath.isNotEmpty) ||
          (suratPengantarPath != null && suratPengantarPath.isNotEmpty);

      if (hasFiles) {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse('$baseUrl/fasilitas/booking'),
        );
        headers.forEach((key, value) {
          if (key.toLowerCase() != 'content-type') {
            request.headers[key] = value;
          }
        });
        request.fields['fasilitas_id'] = fasilitasId.toString();
        request.fields['start_date'] = startDate;
        request.fields['end_date'] = endDate;
        if (recipientName != null) {
          request.fields['recipient_name'] = recipientName;
        }
        if (deliveryAddress != null) {
          request.fields['delivery_address'] = deliveryAddress;
        }
        if (rentalPurpose != null) {
          request.fields['rental_purpose'] = rentalPurpose;
        }
        request.fields['jenis_acara'] = jenisAcara;
        request.fields['butuh_gudang'] = butuhGudang ? '1' : '0';
        request.fields['quantity'] = quantity.toString();
        if (deliveryMethod != null) {
          request.fields['delivery_method'] = deliveryMethod;
        }
        request.fields['payment_method'] = paymentMethod ?? 'tunai';
        request.fields['dengan_supir'] = denganSupir ? '1' : '0';
        if (paymentProofPath != null && paymentProofPath.isNotEmpty) {
          request.files.add(
            await http.MultipartFile.fromPath('payment_proof', paymentProofPath),
          );
        }
        if (suratPengantarPath != null && suratPengantarPath.isNotEmpty) {
          request.files.add(
            await http.MultipartFile.fromPath(
              'surat_pengantar',
              suratPengantarPath,
            ),
          );
        }
        final streamed = await request
            .send()
            .timeout(const Duration(seconds: 15));
        response = await http.Response.fromStream(streamed);
      } else {
        final body = json.encode({
          'fasilitas_id': fasilitasId,
          'start_date': startDate,
          'end_date': endDate,
          'recipient_name': recipientName,
          'delivery_address': deliveryAddress,
          'rental_purpose': rentalPurpose,
          'jenis_acara': jenisAcara,
          'butuh_gudang': butuhGudang,
          'quantity': quantity,
          'delivery_method': deliveryMethod,
          'payment_method': paymentMethod ?? 'tunai',
          'dengan_supir': denganSupir,
        });

        response = await http
            .post(
              Uri.parse('$baseUrl/fasilitas/booking'),
              headers: headers,
              body: body,
            )
            .timeout(const Duration(seconds: 10));
      }

      final responseData = json.decode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'status': 'success',
          'message': responseData['message'] ?? 'Booking berhasil.',
          'data': responseData['data'],
        };
      } else {
        return {
          'status': 'error',
          'message': _extractErrorMessage(
            responseData,
            'Gagal membuat booking.',
          ),
        };
      }
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Riwayat booking fasilitas
  Future<List<dynamic>> getMyFasilitasBookings() async {
    try {
      final headers = await _getHeaders();
      final response = await http.get(
        Uri.parse('$baseUrl/fasilitas/my-bookings'),
        headers: headers,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        return data['data'] ?? [];
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ─── CANCEL (UNIVERSAL) ───

  /// Batalkan booking alat sewa
  Future<Map<String, dynamic>> cancelRentalBooking(int id, {String? reason}) async {
    return _cancelBooking('$baseUrl/rental/booking/$id/cancel', reason);
  }

  /// Batalkan booking kendaraan
  Future<Map<String, dynamic>> cancelMobilBooking(int id, {String? reason}) async {
    return _cancelBooking('$baseUrl/mobil/booking/$id/cancel', reason);
  }

  /// Batalkan booking fasilitas
  Future<Map<String, dynamic>> cancelFasilitasBooking(int id, {String? reason}) async {
    return _cancelBooking('$baseUrl/fasilitas/booking/$id/cancel', reason);
  }

  Future<Map<String, dynamic>> _cancelBooking(String url, String? reason) async {
    try {
      final headers = await _getHeaders();
      final response = await http.delete(
        Uri.parse(url),
        headers: headers,
        body: reason != null ? json.encode({'reason': reason}) : null,
      ).timeout(const Duration(seconds: 10));

      final responseData = json.decode(response.body);

      if (response.statusCode == 200) {
        return {
          'status': 'success',
          'message': responseData['message'] ?? 'Booking berhasil dibatalkan.',
        };
      } else {
        return {
          'status': 'error',
          'message': responseData['message'] ?? 'Gagal membatalkan booking.',
        };
      }
    } catch (e) {
      return {'status': 'error', 'message': 'Terjadi kesalahan: $e'};
    }
  }
}
