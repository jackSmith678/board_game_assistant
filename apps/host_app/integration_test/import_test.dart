import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:host_app/infrastructure/local_library.dart';
import 'package:host_app/presentation/library_page.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

import 'fixture.dart';

final class _SelectedFile extends PlatformFile {
  @override
  Future<int> length() async => fixtureBytes().length;
  @override
  Future<Uint8List> readAsBytes() async => fixtureBytes();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picker extends FilePickerPlatform {
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    if (allowedExtensions?.single != 'zip') throw StateError('Expected ZIP');
    return _SelectedFile();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('local ZIP install and invalid link rejection preserve selection', (
    tester,
  ) async {
    final path =
        '${await getDatabasesPath()}/import-${DateTime.now().microsecondsSinceEpoch}.db';
    final lib = await LocalLibrary.open(path: path);
    final original = FilePickerPlatform.instance;
    FilePickerPlatform.instance = _Picker();
    addTearDown(() async {
      FilePickerPlatform.instance = original;
      await lib.close();
      await deleteDatabase(path);
      final dir = Directory('$path.games');
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tester.pumpWidget(
      MaterialApp(
        home: LibraryPage(library: lib, source: InstallSource.file),
      ),
    );
    await waitFor(find.text('确认'));
    expect(find.textContaining('签名'), findsNothing);
    expect(find.textContaining('官方授权开发者'), findsNothing);
    expect(find.textContaining('击掌接力（测试版）'), findsOneWidget);
    expect(lib.current, isNull);
    await tester.tap(find.text('确认'));
    await waitFor(find.text('已启用'));
    expect(lib.current!.metadata.id, 'demo.relay');
    await tester.tap(find.text('通过链接安装'));
    await waitFor(find.byType(TextField));
    await tester.enterText(
      find.byType(TextField),
      'http://example.invalid/game.zip',
    );
    await tester.tap(find.text('下载游戏包'));
    await waitFor(find.textContaining('HTTPS 直链'));
    expect(lib.games, hasLength(1));
  });
}
