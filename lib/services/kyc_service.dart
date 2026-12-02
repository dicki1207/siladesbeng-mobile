import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/api_config.dart';

class KycService {
  static const int _maxUploadBytes = 5 * 1024 * 1024; // 5 MB (sesuai max:5120 backend)

  String _extractErrorMessage(dynamic responseData, String fallback) {
    if (responseData is Map<String, dynamic>) {
      final errors = responseData['errors'];
      if (errors is Map && errors.isNotEmpty) {
        final firstVal = errors.values.first;
        if (firstVal is List && firstVal.isNotEmpty) {
          return firstVal.first.toString();
        }
        if (firstVal != null) {
          return firstVal.toString();
        }
      }
      final msg = responseData['message']?.toString();
      if (msg != null && msg.trim().isNotEmpty) {
        return msg;
      }
    }
    return fallback;
  }

  Future<Map<String, dynamic>> processKtp({
    required String imagePath,
    String? nik,
    String? name,
    String? address,
    String? rtRw,
    String? kecamatan,
    String? desa,
  }) async {
    try {
      final imgFile = File(imagePath);
      if (!await imgFile.exists()) {
        return {
          'status': 'error',
          'message': 'Berkas foto e-KTP tidak ditemukan. Silakan foto ulang.',
        };
      }
      final int byteLen = await imgFile.length();
      if (byteLen > _maxUploadBytes) {
        return {
          'status': 'error',
          'message':
              'Ukuran foto e-KTP melebihi batas 5 MB. Silakan gunakan kamera pemindai di aplikasi.',
        };
      }

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? prefs.getString('token');

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiConfig.baseUrl}/api/kyc/process'),
      );

      request.headers['Accept'] = 'application/json';
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      if (nik != null && nik.trim().isNotEmpty) {
        request.fields['nik'] = nik.trim();
      }
      if (name != null && name.trim().isNotEmpty) {
        request.fields['name'] = name.trim();
      }
      if (address != null && address.trim().isNotEmpty) {
        request.fields['address'] = address.trim();
      }
      if (rtRw != null && rtRw.trim().isNotEmpty) {
        final parts = rtRw.split('/');
        if (parts.isNotEmpty && parts[0].trim().isNotEmpty) {
          request.fields['rt'] = parts[0].trim();
        }
        if (parts.length >= 2 && parts[1].trim().isNotEmpty) {
          request.fields['rw'] = parts[1].trim();
        }
      }
      if (kecamatan != null && kecamatan.trim().isNotEmpty) {
        request.fields['kecamatan'] = kecamatan.trim();
      }
      if (desa != null && desa.trim().isNotEmpty) {
        request.fields['desa'] = desa.trim();
      }

      request.files.add(
        await http.MultipartFile.fromPath('ktp_image', imagePath),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 45),
      );
      final response = await http.Response.fromStream(streamedResponse);

      dynamic responseData;
      try {
        responseData = json.decode(response.body);
      } catch (_) {
        responseData = null;
      }

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          responseData is Map<String, dynamic> &&
          responseData['success'] != false) {
        return {
          'status': 'success',
          'kyc_id': responseData['data']?['kyc_id'],
          'ocr_data': responseData['data']?['ocr_data'],
        };
      } else {
        return {
          'status': 'error',
          'message': _extractErrorMessage(
            responseData,
            'Gagal memproses foto e-KTP (Kode ${response.statusCode}).',
          ),
        };
      }
    } catch (e) {
      return {
        'status': 'error',
        'message':
            'Gagal terhubung saat memproses e-KTP. Periksa koneksi internet Anda.',
      };
    }
  }

  Future<Map<String, dynamic>> submitFace({
    required int kycId,
    required List<Map<String, dynamic>> faceData,
    required String faceImagePath,
    String? nik,
    String? name,
    String? address,
    String? rtRw,
    String? kecamatan,
    String? desa,
  }) async {
    try {
      final faceFile = File(faceImagePath);
      if (!await faceFile.exists()) {
        return {
          'status': 'error',
          'message': 'Foto wajah tidak ditemukan. Silakan ulangi pengambilan wajah.',
        };
      }
      final int byteLen = await faceFile.length();
      if (byteLen > _maxUploadBytes) {
        return {
          'status': 'error',
          'message':
              'Ukuran foto wajah melebihi batas 5 MB. Silakan gunakan foto dengan ukuran lebih kecil.',
        };
      }

      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token') ?? prefs.getString('token');

      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${ApiConfig.baseUrl}/api/kyc/submit'),
      );

      request.headers['Accept'] = 'application/json';
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      request.fields['kyc_id'] = kycId.toString();
      request.fields['face_data'] = json.encode(faceData);

      if (nik != null && nik.trim().isNotEmpty) {
        request.fields['nik'] = nik.trim();
      }
      if (name != null && name.trim().isNotEmpty) {
        request.fields['name'] = name.trim();
      }
      if (address != null && address.trim().isNotEmpty) {
        request.fields['address'] = address.trim();
      }
      if (rtRw != null && rtRw.trim().isNotEmpty) {
        final parts = rtRw.split('/');
        if (parts.isNotEmpty && parts[0].trim().isNotEmpty) {
          request.fields['rt'] = parts[0].trim();
        }
        if (parts.length >= 2 && parts[1].trim().isNotEmpty) {
          request.fields['rw'] = parts[1].trim();
        }
      }
      if (kecamatan != null && kecamatan.trim().isNotEmpty) {
        request.fields['kecamatan'] = kecamatan.trim();
      }
      if (desa != null && desa.trim().isNotEmpty) {
        request.fields['desa'] = desa.trim();
      }

      request.files.add(
        await http.MultipartFile.fromPath('face_image', faceImagePath),
      );

      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 45),
      );
      final response = await http.Response.fromStream(streamedResponse);

      dynamic responseData;
      try {
        responseData = json.decode(response.body);
      } catch (_) {
        responseData = null;
      }

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          responseData is Map<String, dynamic> &&
          responseData['success'] != false) {
        return {
          'status': 'success',
          'message':
              responseData['message']?.toString() ??
              'Data verifikasi berhasil dikirim.',
        };
      } else {
        return {
          'status': 'error',
          'message': _extractErrorMessage(
            responseData,
            'Gagal mengirim verifikasi wajah (Kode ${response.statusCode}).',
          ),
        };
      }
    } catch (e) {
      return {
        'status': 'error',
        'message':
            'Gagal mengirim data verifikasi. Periksa koneksi internet Anda.',
      };
    }
  }
}
