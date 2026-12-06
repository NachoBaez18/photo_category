import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

/// Stores a versioned library snapshot transactionally, preserving photo paths.
class LibraryStore extends GeneratedDatabase {
  LibraryStore(File file) : super(NativeDatabase.createInBackground(file));
  @override
  int get schemaVersion => 1;
  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (_) async {
      await customStatement('CREATE TABLE library (id INTEGER PRIMARY KEY CHECK (id = 1), payload TEXT NOT NULL)');
    },
  );

  Future<List<Map<String, dynamic>>> load(File legacy) async {
    final row = await customSelect('SELECT payload FROM library WHERE id = 1').getSingleOrNull();
    if (row != null) return decode(row.read<String>('payload'));
    if (!await legacy.exists()) return [];
    final data = decode(await legacy.readAsString());
    await save(data);
    return data;
  }

  static List<Map<String, dynamic>> decode(String source) =>
      (jsonDecode(source) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> save(List<Map<String, dynamic>> categories) async {
    final payload = jsonEncode(categories);
    await transaction(() async {
      await customStatement(
        'INSERT INTO library (id, payload) VALUES (1, ?) ON CONFLICT(id) DO UPDATE SET payload = excluded.payload',
        [payload],
      );
    });
  }
}
