import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_category/backup_service.dart';

void main() {
  test('restore stages original bytes without overwriting existing photo', () async {
    final root = await Directory.systemTemp.createTemp('photo_test_');
    try {
      const name = 'photo_1700000000000000.jpg';
      final existing = File('${root.path}/$name');
      await existing.writeAsBytes([9, 8, 7]);
      final bytes = [1, 2, 3, 4];
      final backup = BackupImport([
        {'id': '1', 'name': 'Baby shower', 'icon': 9, 'color': 2, 'photos': [name]}
      ], {name: ArchiveFile('photos/$name', bytes.length, bytes)});
      final created = await backup.stage(root);
      expect(created.single, isNot(name));
      expect(await existing.readAsBytes(), [9, 8, 7]);
      expect(await File('${root.path}/${created.single}').readAsBytes(), bytes);
      expect(backup.categories.single['photos'], created);
    } finally {
      await root.delete(recursive: true);
    }
  });
}
