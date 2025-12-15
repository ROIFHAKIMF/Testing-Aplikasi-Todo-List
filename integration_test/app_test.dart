import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rest_api_demo/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Full App Integration Test', () {
    testWidgets(
      'should log in, create a task, and then delete it',
      (WidgetTester tester) async {
        // 1. Jalankan aplikasi
        app.main();
        await tester.pumpAndSettle();

        // --- TAHAP LOGIN ---
        print('Testing Login...');
        // Cari field email dan password
        final emailField = find.byType(TextFormField).first;
        final passwordField = find.byType(TextFormField).last;

        // Masukkan kredensial
        await tester.enterText(emailField, 'roif@gmail.com');
        await tester.enterText(passwordField, '12345678');

        // Tekan tombol Login
        await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
        
        // Tunggu semua proses (login, fetch data, navigasi) selesai
        await tester.pumpAndSettle(const Duration(seconds: 5));

        // Verifikasi login berhasil dengan mencari judul halaman task list
        expect(find.textContaining('My Tasks'), findsOneWidget);
        print('Login successful.');

        // --- TAHAP TAMBAH DATA ---
        print('Testing Add Task...');
        const String taskTitle = 'Integration Test Task';

        // Tekan tombol Floating Action Button (+)
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();

        // Cari field judul dan deskripsi di halaman AddTaskScreen
        final titleField = find.byType(TextField).first;
        final descField = find.byType(TextField).last;

        // Masukkan data task baru
        await tester.enterText(titleField, taskTitle);
        await tester.enterText(descField, 'This is created by an automated test.');
        
        // Tekan tombol simpan
        await tester.tap(find.widgetWithText(ElevatedButton, 'Simpan'));
        await tester.pumpAndSettle(const Duration(seconds: 3));

        // Verifikasi task baru muncul di daftar
        expect(find.text(taskTitle), findsOneWidget);
        print('Add Task successful.');

        // --- TAHAP HAPUS DATA ---
        print('Testing Delete Task...');
        
        // Cari tombol hapus yang spesifik untuk task yang baru dibuat
        final deleteButton = find.descendant(
          of: find.widgetWithText(Card, taskTitle),
          matching: find.byIcon(Icons.delete),
        );

        // Tekan tombol hapus
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();

        // Verifikasi dialog konfirmasi muncul
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('Hapus Task'), findsOneWidget);

        // Tekan tombol "Hapus" di dalam dialog
        await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
        await tester.pumpAndSettle(const Duration(seconds: 3));

        // Verifikasi task tersebut sudah tidak ada lagi di daftar
        expect(find.text(taskTitle), findsNothing);
        print('Delete Task successful.');
        print('All tests passed!');
      },
    );
  });
}
