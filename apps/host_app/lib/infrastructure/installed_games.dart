import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'game_package.dart';

typedef Installation = ({String folder, GamePackage game});
typedef Installations = Map<String, List<Installation>>;

/// SQLite commits references only after all files are written. A failure
/// before commit leaves at most an unreferenced private staging directory.
final class InstalledGames {
  InstalledGames(String dbPath) : root = Directory('$dbPath.games');
  final Directory root;
  static const key = 'gamePackages';
  static final _folder = RegExp(r'^pkg-[a-zA-Z0-9_-]+$');
  static const limit = 24;
  bool damaged = false;

  Future<Installations> load(DatabaseExecutor db) async {
    final rows = await db.query(
      'app_settings',
      where: 'key=?',
      whereArgs: [key],
    );
    final result = <String, List<Installation>>{};
    if (rows.isEmpty) return result;
    try {
      final map = jsonDecode(rows.single['value_json'] as String) as Map;
      for (final entry in map.entries.take(limit)) {
        final versions = <Installation>[];
        for (final folder in (entry.value as List).take(2)) {
          try {
            if (folder is! String || !_folder.hasMatch(folder)) {
              throw const FormatException();
            }
            final game = await GamePackage.open(
              Directory('${root.path}/$folder'),
            );
            if (game.metadata.id != entry.key ||
                versions.isNotEmpty &&
                    game.publisher != versions.first.game.publisher) {
              throw const FormatException();
            }
            versions.add((folder: folder, game: game));
          } catch (_) {
            damaged = true;
          }
        }
        if (versions.isNotEmpty) result[entry.key as String] = versions;
      }
    } catch (_) {
      damaged = true;
    }
    return result;
  }

  Future<Installation> stage(GamePackage game) async {
    await root.create(recursive: true);
    final dir = await root.createTemp('pkg-');
    try {
      await game.extract(dir);
      final installed = await GamePackage.open(dir);
      return (
        folder: dir.path.split(Platform.pathSeparator).last,
        game: installed,
      );
    } catch (_) {
      await dir.delete(recursive: true);
      rethrow;
    }
  }

  static Future<void> save(DatabaseExecutor tx, Installations games) async {
    await tx.insert('app_settings', {
      'key': key,
      'value_json': jsonEncode({
        for (final e in games.entries)
          e.key: e.value.map((x) => x.folder).toList(),
      }),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> discard(Installation version) async {
    if (!_folder.hasMatch(version.folder)) return;
    try {
      await Directory('${root.path}/${version.folder}').delete(recursive: true);
    } on FileSystemException {
      // The pointer is already gone. Never undo a committed installation.
    }
  }
}
