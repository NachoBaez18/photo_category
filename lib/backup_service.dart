import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart' show ZipFileEncoder;
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';

class BackupService {
  static final _safeName = RegExp(r'^photo_[0-9]+\.[a-zA-Z0-9]*$');

  static Future<bool> export(Directory root, List<Map<String, dynamic>> categories) async {
    final temp = await Directory.systemTemp.createTemp('photo_backup_');
    try {
      final manifest = File('${temp.path}/metadata.json');
      await manifest.writeAsString(jsonEncode({'version': 1, 'categories': categories}));
      final zip = File('${temp.path}/backup.zip');
      final encoder = ZipFileEncoder();
      encoder.create(zip.path);
      try {
        encoder.addFile(manifest, 'metadata.json');
        final names = <String>{};
        var total = await manifest.length();
        for (final category in categories) {
          for (final name in (category['photos'] as List).cast<String>()) {
            if (!_safeName.hasMatch(name)) throw const FormatException('Nombre de foto inválido');
            if (!names.add(name)) continue;
            final file = File('${root.path}/$name');
            total += await file.length();
            if (total > 500 * 1024 * 1024) throw const FormatException('Selecciona menos fotografías o exporta por categoría');
            encoder.addFile(file, 'photos/$name');
          }
        }
      } finally { encoder.close(); }
      if (await zip.length() > 250 * 1024 * 1024) throw const FormatException('Exporta por categoría para reducir el tamaño del respaldo');
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final result = await FilePicker.platform.saveFile(
        dialogTitle: 'Guardar respaldo',
        fileName: 'photo_category_$stamp.zip',
        type: FileType.custom,
        allowedExtensions: ['zip'],
        bytes: await zip.readAsBytes(),
      );
      return result != null;
    } finally { await temp.delete(recursive: true); }
  }

  static Future<BackupImport?> pick() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    final path = result?.files.single.path;
    if (path == null) return null;
    final file = File(path);
    if (await file.length() > 250 * 1024 * 1024) throw const FormatException('Respaldo demasiado grande para esta versión');
    final archive = ZipDecoder().decodeBytes(await file.readAsBytes(), verify: true);
    final entries = <String, ArchiveFile>{};
    var total = 0;
    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      total += entry.size;
      if (total > 500 * 1024 * 1024 || entries.containsKey(entry.name)) throw const FormatException('Respaldo inválido o demasiado grande');
      if (entry.name != 'metadata.json' && (!entry.name.startsWith('photos/') || !_safeName.hasMatch(entry.name.substring(7)))) throw const FormatException('Ruta inválida');
      entries[entry.name] = entry;
    }
    final metadata = entries['metadata.json'];
    if (metadata == null || metadata.size > 5 * 1024 * 1024) throw const FormatException('Manifiesto inválido');
    final data = jsonDecode(utf8.decode(metadata.content as List<int>)) as Map;
    if (data['version'] != 1) throw const FormatException('Versión de respaldo no compatible');
    final categories = <Map<String, dynamic>>[];
    final photos = <String, ArchiveFile>{};
    final ids = <String>{};
    for (final raw in data['categories'] as List) {
      final c = Map<String, dynamic>.from(raw as Map);
      if (c['id'] is! String || !ids.add(c['id'] as String) || c['name'] is! String || (c['name'] as String).trim().isEmpty || c['icon'] is! int || (c['icon'] as int) < 0 || (c['icon'] as int) > 19) throw const FormatException('Categoría inválida');
      for (final name in (c['photos'] as List).cast<String>()) {
        if (!_safeName.hasMatch(name) || photos.containsKey(name)) throw const FormatException('Foto inválida o duplicada');
        final entry = entries['photos/$name'];
        if (entry == null) throw const FormatException('Falta una fotografía');
        photos[name] = entry;
      }
      final color = c['color'];
      if (color != null && (color is! int || color < 0 || color > 7)) throw const FormatException('Color inválido');
      categories.add(c);
    }
    return BackupImport(categories, photos);
  }
}

class BackupImport {
  BackupImport(this.categories, this.photos);
  final List<Map<String, dynamic>> categories;
  final Map<String, ArchiveFile> photos;

  /// Write new unique files before committing metadata; never overwrite existing originals.
  Future<List<String>> stage(Directory root) async {
    final created = <String>[];
    final mapping = <String, String>{};
    try {
            for (final entry in photos.entries) {
        String name;
        name = entry.key;
        var stamp = int.parse(name.split('.').first.split('_').last);
        while (await File('${root.path}/$name').exists()) {
          name = 'photo_${++stamp}.${entry.key.split('.').last}';
        }
        created.add(name);
        await File('${root.path}/$name').writeAsBytes(entry.value.content as List<int>, flush: true);
        mapping[entry.key] = name;
      }
      for (final c in categories) {
        c['photos'] = (c['photos'] as List).map((n) => mapping[n]!).toList();
      }
      return created;
    } catch (_) {
      for (final name in created) {
        final f = File('${root.path}/$name');
        if (await f.exists()) await f.delete();
      }
      rethrow;
    }
  }
}
