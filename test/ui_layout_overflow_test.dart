import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:siladesbeng_mobile/core/theme.dart';
import 'package:siladesbeng_mobile/features/admin/admin_portal_page.dart';
import 'package:siladesbeng_mobile/features/admin/create_news_page.dart';
import 'package:siladesbeng_mobile/features/home/all_services_page.dart';
import 'package:siladesbeng_mobile/features/news/kabar_daerah_page.dart';
import 'package:siladesbeng_mobile/features/news/news_detail_page.dart';
import 'package:siladesbeng_mobile/features/transaction/transaction_history_page.dart';

Widget buildTestableWidget(Widget child, {bool isDark = false}) {
  return ScreenUtilInit(
    designSize: const Size(375, 812),
    minTextAdapt: true,
    splitScreenMode: true,
    builder: (context, _) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        home: child,
      );
    },
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'has_seen_admin_portal_tour': true,
      'auth_token': 'mock_token_123',
      'user_role': 'admin_rt',
      'is_verified': true,
      'profile_name': 'Pengurus RT 02 Pematang Duku Timur',
    });
  });

  group('SegiDaerah Anti-Overflow & Editorial Workflow Smoke Tests', () {
    testWidgets('AdminPortalPage renders without overflow on 360x640 screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildTestableWidget(const AdminPortalPage(), isDark: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);

      expect(find.text('Buku Induk & Data Warga'), findsOneWidget);
      expect(find.text('Pengumuman & Gotong Royong'), findsOneWidget);
      expect(find.text('Kabar & Berita Wilayah'), findsOneWidget);
      expect(find.text('Kelola Pengaduan Warga'), findsNothing);
    });

    testWidgets('AllServicesPage renders without overflow on narrow 320x568 screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        buildTestableWidget(const AllServicesPage(initialServices: []), isDark: false),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('TransactionHistoryPage renders without overflow and excludes Laporan Warga & Pasar Daerah chips', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildTestableWidget(const TransactionHistoryPage(), isDark: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Laporan Warga'), findsNothing);
      expect(find.text('Pasar Daerah'), findsNothing);
    });

    testWidgets('KabarDaerahPage & CreateNewsPage Editorial Workflow render cleanly on 360x640 screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildTestableWidget(const KabarDaerahPage(), isDark: false));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Berita Daerah'), findsWidgets);
      expect(find.text('Pengumuman'), findsWidgets);

      await tester.pumpWidget(
        buildTestableWidget(
          const CreateNewsPage(initialCategory: 'Berita'),
          isDark: false,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Simpan Draf'), findsOneWidget);
      expect(find.text('Bantuan Menulis AI SegiDaerah'), findsOneWidget);
    });

    testWidgets('NewsDetailPage displays publisher, views_count, cancelled state, and contributor credits without overflow', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sampleItem = <String, dynamic>{
        'id': 42,
        'title': 'Gotong Royong Bersih Lingkungan RT 02 Desa Pematang Duku Timur',
        'category': 'Gotong Royong',
        'date': '2026-11-11',
        'desc': 'Warga melaksanakan kegiatan gotong royong membersihkan saluran air.',
        'location': 'Desa Pematang Duku Timur',
        'author': 'Budi Santoso',
        'publisher': 'Admin Desa Pematang Duku Timur',
        'workflow_state': 'cancelled',
        'cancellation_reason': 'Cuaca hujan deras sejak pagi hari.',
        'views_count': 128,
        'photo_credits': ['Ahmad', 'Siti'],
        'text_credits': ['Rina'],
      };

      await tester.pumpWidget(
        buildTestableWidget(NewsDetailPage(newsItem: sampleItem), isDark: false),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Diterbitkan: Admin Desa Pematang Duku Timur'), findsOneWidget);
      expect(find.textContaining('Dibaca 128 kali'), findsOneWidget);
      expect(find.textContaining('Cuaca hujan deras sejak pagi hari.'), findsOneWidget);
      expect(find.text('Tambah Dokumentasi'), findsOneWidget);
    });

    testWidgets('AllServicesPage grid cards & category filter render without overflow on 360x640 screen', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final sampleServices = <Map<String, dynamic>>[
        {
          'type': 'rental',
          'name': 'Sound System Komplit dengan Organ Tunggal Acara Desa',
          'price': 1500000,
          'satuan': 'hari',
          'image': '',
        },
        {
          'type': 'rental',
          'name': 'Kursi',
          'price': 100000,
          'image': '',
        },
        {
          'type': 'gas',
          'name': 'Gas LPG 3 Kg Bersubsidi',
          'price': 22000,
          'satuan': 'tabung',
          'image': '',
        },
      ];

      await tester.pumpWidget(
        buildTestableWidget(
          AllServicesPage(initialServices: sampleServices),
          isDark: false,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Semua'), findsOneWidget);
      expect(find.text('Gas LPG'), findsOneWidget);
      expect(find.text('Kursi'), findsOneWidget);

      await tester.tap(find.text('Gas LPG'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
      expect(find.text('Gas LPG 3 Kg Bersubsidi'), findsOneWidget);
      expect(find.text('Kursi'), findsNothing);
    });
  });
}
