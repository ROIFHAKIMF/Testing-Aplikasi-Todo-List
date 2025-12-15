import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:rest_api_demo/api/task_api.dart';
import 'package:rest_api_demo/local/task_local_db.dart';
import 'package:rest_api_demo/providers/task_provider.dart';
import 'package:rest_api_demo/screens/login_screen.dart';

// 1. Impor file yang akan di-generate oleh build_runner
import 'widget_test.mocks.dart';

// 2. Anotasi untuk memberitahu build_runner kelas apa yang perlu di-mock
@GenerateMocks([TaskApiService, TaskLocalDb])
void main() {
  // 3. Gunakan kelas mock yang sudah di-generate
  late MockTaskApiService mockApiService;
  late MockTaskLocalDb mockLocalDb;
  late TaskProvider taskProvider;

  // Helper untuk me-render LoginScreen dengan provider yang dibutuhkan
  Future<void> pumpLoginScreen(WidgetTester tester) async {
    // Inisialisasi provider dengan mock object
    taskProvider = TaskProvider(mockApiService, mockLocalDb);
    
    await tester.pumpWidget(
      ChangeNotifierProvider<TaskProvider>.value(
        value: taskProvider,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
  }

  // Dijalankan sebelum setiap tes
  setUp(() {
    mockApiService = MockTaskApiService();
    mockLocalDb = MockTaskLocalDb();
    // Atur default behavior untuk mock yang sering dipanggil jika perlu
    when(mockLocalDb.getAllTasks()).thenAnswer((_) async => []);
  });

  group('Login Screen Widget Tests', () {
    testWidgets('UI Awal harus menampilkan semua widget yang diperlukan', (tester) async {
      await pumpLoginScreen(tester);

      // Verifikasi keberadaan widget berdasarkan tipenya (lebih andal)
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.widgetWithText(ElevatedButton, 'Login'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Belum punya akun? Register'), findsOneWidget);
    });

    testWidgets('Harus menampilkan error validasi untuk field yang kosong', (tester) async {
      await pumpLoginScreen(tester);

      // Tekan tombol login tanpa mengisi apa pun
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pump(); // Render ulang UI untuk menampilkan pesan error

      // Verifikasi pesan error yang sesuai dengan implementasi Anda
      expect(find.text('Masukkan email'), findsOneWidget);
      expect(find.text('Masukkan password'), findsOneWidget);
    });

    testWidgets('Harus menampilkan indikator loading saat otentikasi', (tester) async {
      final completer = Completer<Map<String, dynamic>?>();
      when(mockApiService.login(any, any)).thenAnswer((_) => completer.future);

      await pumpLoginScreen(tester);

      await tester.enterText(find.byType(TextFormField).first, 'test@test.com');
      await tester.enterText(find.byType(TextFormField).last, 'password');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      
      await tester.pump(); // Frame pertama menampilkan loading

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Selesaikan proses login dan tunggu UI stabil
      completer.complete({'access_token': 'fake_token', 'user': {'id': '1'}});
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Harus menampilkan SnackBar saat login gagal', (tester) async {
      // Simulasikan API mengembalikan null saat login gagal (sesuai implementasi)
      when(mockApiService.login(any, any)).thenAnswer((_) async => null);

      await pumpLoginScreen(tester);

      await tester.enterText(find.byType(TextFormField).first, 'wrong@test.com');
      await tester.enterText(find.byType(TextFormField).last, 'wrong');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));

      await tester.pumpAndSettle(); // Tunggu provider memproses & UI menampilkan SnackBar

      expect(find.byType(SnackBar), findsOneWidget);
      // Provider akan mengatur pesan error yang kemudian ditampilkan oleh SnackBar.
      expect(find.text('Invalid email or password.'), findsOneWidget);
    });
  });
}
