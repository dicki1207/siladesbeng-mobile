import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/theme.dart';
import 'package:siladesbeng_mobile/core/verification_guard.dart';
import 'package:siladesbeng_mobile/features/assistant/assistant_page.dart';
import 'package:siladesbeng_mobile/features/profile/verification/verification_page.dart';
import 'package:siladesbeng_mobile/features/auth/forgot_password_page.dart';
import 'package:siladesbeng_mobile/features/auth/login_page.dart';
import 'package:siladesbeng_mobile/features/auth/register_page.dart';
import 'package:siladesbeng_mobile/features/gas/gas_booking_page.dart';
import 'package:siladesbeng_mobile/features/gas/gas_page.dart';
import 'package:siladesbeng_mobile/features/home/search_page.dart';
import 'package:siladesbeng_mobile/features/notification/notification_page.dart';
import 'package:siladesbeng_mobile/features/profile/mutation/domicile_transfer_page.dart';
import 'package:siladesbeng_mobile/features/profile/partnership/partnership_page.dart';
import 'package:siladesbeng_mobile/features/profile/profile_page.dart';
import 'package:siladesbeng_mobile/features/profile/region_directory/region_directory_page.dart';
import 'package:siladesbeng_mobile/features/profile/saldo/saldo_alamat_page.dart';
import 'package:siladesbeng_mobile/features/rental/car_rental_page.dart';
import 'package:siladesbeng_mobile/features/rental/facility_rental_page.dart';
import 'package:siladesbeng_mobile/features/rental/rental_booking_page.dart';
import 'package:siladesbeng_mobile/features/rental/tool_package_booking_page.dart';

Widget _wrapScreen(Widget child) {
  return ScreenUtilInit(
    designSize: const Size(375, 812),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (context, _) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.light,
        home: child,
      );
    },
  );
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID', null);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'has_seen_admin_portal_tour': true,
      'has_seen_tool_rental_tour': true,
      'has_seen_gas_tour': true,
      'has_seen_car_rental_tour': true,
      'has_seen_facility_tour': true,
      'has_seen_home_tour': true,
      'auth_token': 'mock_token_123',
      'user_role': 'user',
      'is_verified': true,
      'profile_name': 'Warga Uji Bengkalis',
      'profile_email': 'warga@example.com',
      'profile_desa': 'Desa Pematang Duku Timur',
    });
  });

  Future<void> pumpOnMobile(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(_wrapScreen(page));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
  }

  group('Alur Autentikasi Mobile', () {
    testWidgets('LoginPage render & tombol Google Login tampil tanpa overflow', (tester) async {
      await pumpOnMobile(tester, const LoginPage());
      expect(find.textContaining('Google'), findsWidgets);
    });

    testWidgets('RegisterPage & ForgotPasswordPage render tanpa overflow', (tester) async {
      await pumpOnMobile(tester, const RegisterPage());
      await pumpOnMobile(tester, const ForgotPasswordPage());
    });
  });

  group('Alur 4 Layanan Utama & Booking (Gas, Sewa Alat, Mobil, Fasilitas)', () {
    testWidgets('GasPage & GasBookingPage render lengkap tanpa overflow', (tester) async {
      await pumpOnMobile(tester, const GasPage());
      await pumpOnMobile(
        tester,
        GasBookingPage(
          item: {
            'id': 1,
            'jenis_gas': 'Gas LPG 3 Kg',
            'name': 'Gas LPG 3 Kg',
            'harga_satuan': 22000,
            'price': 22000,
            'stok': 15,
            'region': {'name': 'Desa Pematang Duku Timur'},
          },
        ),
      );
      expect(find.textContaining('Gas'), findsWidgets);
    });

    testWidgets('ToolPackageBookingPage & RentalBookingPage (Sewa Alat per_activity + SOP + antar/jemput)', (tester) async {
      await pumpOnMobile(tester, const ToolPackageBookingPage());
      await pumpOnMobile(
        tester,
        RentalBookingPage(
          item: {
            'id': 7,
            'name': 'Paket Tenda & Kursi BUMDes',
            'price': 250000,
            'billing_basis': 'per_activity',
            'type': 'paket',
            'is_package': false,
            'package_items': [
              {
                'barang_id': 7,
                'quantity': 1,
                'price': 250000,
                'billing_basis': 'per_activity',
              },
            ],
          },
          category: 'Paket Sewa Alat',
          initialDuration: 2,
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Diantar Petugas'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Diantar Petugas'), findsOneWidget);
      expect(find.text('Ambil Sendiri'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Persetujuan Ketentuan & SOP Penyewaan'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Persetujuan Ketentuan & SOP Penyewaan'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Biaya Sewa (Per Kegiatan)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Biaya Sewa (Per Kegiatan)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CarRentalPage & RentalBookingPage (Mobil) render tanpa overflow', (tester) async {
      await pumpOnMobile(tester, const CarRentalPage());
      await pumpOnMobile(
        tester,
        RentalBookingPage(
          item: {
            'id': 3,
            'name': 'Pick-Up BUMDes L300',
            'price': 350000,
            'type': 'mobil',
            'opsi_supir': 'bisa lepas kunci atau dengan supir',
          },
          category: 'Sewa Mobil',
          initialDuration: 1,
        ),
      );
      expect(find.text('Penyewaan Kendaraan'), findsOneWidget);
    });

    testWidgets('FacilityRentalPage & RentalBookingPage (Fasilitas) render tanpa overflow', (tester) async {
      await pumpOnMobile(tester, const FacilityRentalPage(initialTabIndex: 0));
      await pumpOnMobile(
        tester,
        RentalBookingPage(
          item: {
            'id': 5,
            'name': 'Gedung Serbaguna Desa',
            'price': 400000,
            'type': 'fasilitas',
            'location': 'Balai Desa Pematang Duku Timur',
          },
          category: 'Fasilitas Umum',
          initialDuration: 1,
        ),
      );
      expect(find.text('Penyewaan Fasilitas'), findsOneWidget);
    });
  });

  group('Alur Pencarian, Notifikasi, Asisten, Profil & Wilayah', () {
    testWidgets('SearchPage, NotificationPage, AssistantPage render tanpa overflow', (tester) async {
      await pumpOnMobile(
        tester,
        const SearchPage(
          initialQuery: '',
          unitPelayanan: [],
          announcements: [],
          banners: [],
          services: [],
        ),
      );
      await pumpOnMobile(tester, const NotificationPage());
      await pumpOnMobile(tester, const AssistantPage());
    });

    testWidgets('ProfilePage, SaldoAlamatPage, DomicileTransferPage render tanpa overflow', (tester) async {
      await pumpOnMobile(tester, const ProfilePage());
      await pumpOnMobile(tester, const SaldoAlamatPage());
      await pumpOnMobile(tester, const DomicileTransferPage());
    });

    testWidgets('PartnershipPage & RegionDirectoryPage render tanpa overflow', (tester) async {
      await pumpOnMobile(
        tester,
        PartnershipPage(isLoggedIn: true, onLoginRequest: () {}),
      );
      await pumpOnMobile(tester, const RegionDirectoryPage());
    });
  });

  group('Alur Verifikasi e-KYC Mobile (KTP & Wajah)', () {
    test('VerificationGuard.statusFromApi memetakan verified, pending, rejected, unverified', () {
      expect(VerificationGuard.statusFromApi({'verification_status': 'verified'}), 'verified');
      expect(VerificationGuard.statusFromApi({'verification_status': 'pending'}), 'pending');
      expect(VerificationGuard.statusFromApi({'verification_status': 'rejected'}), 'rejected');
      expect(VerificationGuard.statusFromApi({'verification_status': 'unverified'}), 'unverified');
      expect(VerificationGuard.isVerifiedFromApi({'verification_status': 'pending'}), isFalse);
      expect(VerificationGuard.isVerifiedFromApi({'verification_status': 'verified'}), isTrue);
    });

    testWidgets('VerificationPage & status pending/rejected pada ProfilePage render tanpa overflow', (tester) async {
      SharedPreferences.setMockInitialValues({
        'has_seen_profile_tour': true,
        'auth_token': 'mock_token_123',
        'user_role': 'user',
        'is_verified': false,
        'verification_status': 'pending',
        'profile_name': 'Warga Uji Bengkalis',
        'profile_email': 'warga@example.com',
        'profile_desa': 'Desa Pematang Duku Timur',
      });
      await pumpOnMobile(tester, const ProfilePage());
      expect(find.text('Menunggu Verifikasi Admin Desa'), findsOneWidget);

      await pumpOnMobile(tester, const VerificationPage());
    });
  });
}
