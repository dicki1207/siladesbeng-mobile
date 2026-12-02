import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/features/profile/verification/verification_page.dart';

/// Gerbang verifikasi lanjutan (KYC) untuk unit pelayanan.
///
/// Pola yang dipakai: warga tetap boleh melihat-lihat etalase layanan, tapi
/// aksi transaksinya (pesan / sewa) dikunci sampai KYC lolos.
///
/// PENTING: ini murni lapisan UX. `is_verified` cuma bool di SharedPreferences
/// milik HP warga, jadi tidak bisa dijadikan kontrol keamanan — backend tetap
/// wajib menolak request booking dari akun yang belum lolos KYC.
class VerificationGuard {
  const VerificationGuard._();

  static const String prefsKey = 'is_verified';
  static const String statusPrefsKey = 'verification_status';

  /// Mengambil status verifikasi terstandar dari payload user API:
  /// `'verified'`, `'pending'`, `'rejected'`, atau `'unverified'`.
  static String statusFromApi(Map<String, dynamic>? user) {
    if (user == null) return 'unverified';

    final raw =
        (user['verification_status'] ?? user['kyc_status'])
            ?.toString()
            .toLowerCase()
            .trim() ??
        '';

    if (raw == 'verified' || raw == 'approved' || user['is_verified'] == true) {
      return 'verified';
    }
    if (raw == 'pending' || raw == 'menunggu') {
      return 'pending';
    }
    if (raw == 'rejected' || raw == 'ditolak') {
      return 'rejected';
    }
    return 'unverified';
  }

  /// Menerjemahkan payload user dari API jadi status KYC boolean.
  ///
  /// Sengaja TIDAK memakai keberadaan NIK sebagai bukti: NIK bisa terisi dari
  /// form pendaftaran atau diinput admin tanpa warga pernah lewat KYC (scan
  /// KTP + rekam wajah), jadi "punya NIK" bukan tanda sudah terverifikasi.
  static bool isVerifiedFromApi(Map<String, dynamic>? user) {
    return statusFromApi(user) == 'verified';
  }

  static Future<bool> isVerified() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(prefsKey) ?? false;
  }

  static Future<String> getStatus() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(prefsKey) == true) return 'verified';
    return prefs.getString(statusPrefsKey) ?? 'unverified';
  }

  /// `true` kalau warga boleh lanjut transaksi. Kalau belum terverifikasi,
  /// dialog status/ajakan KYC ditampilkan dan hasilnya `false`.
  static Future<bool> ensureVerified(
    BuildContext context, {
    required String serviceName,
  }) async {
    final status = await getStatus();
    if (status == 'verified') return true;
    if (!context.mounted) return false;

    final bool isPending = status == 'pending';
    final bool isRejected = status == 'rejected';

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.r),
        ),
        title: Row(
          children: [
            Icon(
              isPending
                  ? Icons.hourglass_top_rounded
                  : (isRejected
                        ? Icons.error_outline_rounded
                        : Icons.verified_user_outlined),
              color: isPending
                  ? const Color(0xFF0284C7)
                  : (isRejected
                        ? Colors.redAccent
                        : Theme.of(ctx).primaryColor),
              size: 24.sp,
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Text(
                isPending
                    ? 'Verifikasi Sedang Ditinjau'
                    : (isRejected
                          ? 'Verifikasi Perlu Diulang'
                          : 'Verifikasi Diperlukan'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          isPending
              ? 'Pengajuan e-KTP dan wajah Anda sedang ditinjau oleh Admin Desa. Akses $serviceName akan terbuka otomatis setelah pengajuan disetujui.'
              : (isRejected
                    ? 'Pengajuan verifikasi sebelumnya belum dapat disetujui oleh Admin Desa. Silakan unggah ulang foto e-KTP dan wajah yang jelas untuk menggunakan $serviceName.'
                    : 'Untuk menggunakan $serviceName, Anda harus memverifikasi identitas (KYC) terlebih dahulu. Prosesnya cukup sekali: pindai e-KTP lalu verifikasi wajah.'),
          style: TextStyle(fontSize: 13.5.sp, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              isPending ? 'Mengerti' : 'Nanti',
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const VerificationPage()),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).primaryColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10.r),
              ),
            ),
            child: Text(
              isPending
                  ? 'Perbarui Pengajuan'
                  : (isRejected ? 'Ajukan Ulang' : 'Verifikasi Sekarang'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    return false;
  }
}

/// Spanduk peringatan di atas halaman unit pelayanan, supaya warga tahu sejak
/// awal bahwa pemesanan butuh KYC — bukan baru ditolak di langkah terakhir.
/// Otomatis menghilang kalau akunnya sudah terverifikasi.
class VerificationBanner extends StatefulWidget {
  const VerificationBanner({super.key});

  @override
  State<VerificationBanner> createState() => _VerificationBannerState();
}

class _VerificationBannerState extends State<VerificationBanner> {
  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
