import 'dart:convert';
import 'dart:io';
import 'package:cardminder/models/app_settings.dart';
import 'package:cardminder/services/backup_crypto.dart';
import 'package:cardminder/services/backup_service.dart';
import 'package:cardminder/theme/app_theme.dart';
import 'package:cardminder/widgets/backup_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Backup Dialogs Landscape & Constrained Viewport Tests', () {
    testWidgets(
      'SetBackupPasswordDialog renders without overflow and is scrollable',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 320);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SetBackupPasswordDialog()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Set Backup Password'), findsOneWidget);
        expect(find.byType(SingleChildScrollView), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'UnlockBackupPasswordDialog renders without overflow and is scrollable',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 320);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: UnlockBackupPasswordDialog(
                file: File('dummy_backup.cardminder'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Unlock Backup'), findsOneWidget);
        expect(find.byType(SingleChildScrollView), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RestoreConfirmDialog renders without overflow and is scrollable',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(800, 320);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final backupData = BackupData(
          cards: [],
          settings: AppSettings(userName: 'Test User'),
          exportDate: DateTime(2026, 9, 5, 12, 0),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: RestoreConfirmDialog(backupData: backupData)),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Restore Backup?'), findsOneWidget);
        expect(find.byType(SingleChildScrollView), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('SetBackupPasswordDialog', () {
    /// Opens the dialog; [onClosed] gets the value it pops with.
    Future<void> openDialog(
      WidgetTester tester, {
      ValueChanged<String?>? onClosed,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  final result = await showDialog<String>(
                    context: context,
                    builder: (_) => const SetBackupPasswordDialog(),
                  );
                  onClosed?.call(result);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Future<void> enterPasswords(
      WidgetTester tester,
      String password,
      String confirm,
    ) async {
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), password);
      await tester.enterText(fields.at(1), confirm);
      await tester.tap(find.text('Backup'));
      await tester.pumpAndSettle();
    }

    testWidgets('rejects passwords shorter than 8 characters', (tester) async {
      await openDialog(tester);
      await enterPasswords(tester, '1234', '1234');

      expect(find.text('Use at least 8 characters'), findsOneWidget);
      expect(find.byType(SetBackupPasswordDialog), findsOneWidget);
    });

    testWidgets('rejects a confirmation that does not match', (tester) async {
      await openDialog(tester);
      await enterPasswords(tester, 'long enough pw', 'long enough pv');

      expect(find.text("Passwords don't match"), findsOneWidget);
    });

    testWidgets('shows how long the password would take to guess', (
      tester,
    ) async {
      await openDialog(tester);
      await tester.enterText(find.byType(TextFormField).first, 'kqzvbnmt');
      await tester.pump();

      expect(find.textContaining('about 4 weeks'), findsOneWidget);
      expect(find.textContaining('Weak'), findsOneWidget);
    });

    testWidgets('closes with the password when both fields match', (
      tester,
    ) async {
      String? result;
      await openDialog(tester, onClosed: (value) => result = value);

      await enterPasswords(tester, 'correct horse 42', 'correct horse 42');

      expect(result, 'correct horse 42');
      expect(find.byType(SetBackupPasswordDialog), findsNothing);
    });
  });

  group('UnlockBackupPasswordDialog', () {
    testWidgets('unlocks a backup made with an old 4-digit PIN', (
      tester,
    ) async {
      final payload = jsonEncode({
        'app': 'CardMinder',
        'version': 2,
        'exportDate': '2026-02-01T10:00:00.000',
        'cards': [],
        'settings': AppSettings(userName: 'Sam').toJson(),
      });
      final file = await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('unlock_test');
        return File('${dir.path}/old.cmbk')
          ..writeAsStringSync(BackupCrypto.encrypt(payload, '1234'));
      });

      BackupData? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await showDialog<BackupData>(
                    context: context,
                    builder: (_) => UnlockBackupPasswordDialog(file: file!),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField), '1234');
      await tester.tap(find.text('Unlock'));

      // Decryption runs in a background isolate, so wait for it for real.
      for (var i = 0; i < 100 && result == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }

      expect(result?.settings.userName, 'Sam');
    });
  });
}
