import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';

class BackupService {
  static final _safeName = RegExp(r'^photo_[0-9]+\.[a-zA-Z0-9]*$');

  static Future<bool> export(Directory root, List<Map<String, dynamic>> categories) async {
    final archive = Archive();
    final manifest = utf8.encode(jsonEncode({'version': 1, 'categories': categories}));
    archive.addFile(ArchiveFile('metadata.json', manifest.length, manifest));
    final names = <String>{};
    for (final category in categories) {
      for (final name in (category['photos'] as List).cast<String>()) {
        if (!_safeName.hasMatch(name)) throw const FormatException('Nombre de foto inválido');
        if (!names.add(name)) continue;
        final bytes = await File('${root.path}/$name').readAsBytes();
        archive.addFile(ArchiveFile('photos/$name', bytes.length, bytes));
      }
    }
    final bytes = ZipEncoder().encode(archive);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final result = await FilePicker.platform.saveFile(
      dialogTitle: 'Guardar respaldo',
      fileName: 'photo_category_$stamp.zip',
      type: FileType.custom,
      allowedExtensions: ['zip'],
      bytes: Uint8List.fromList(bytes),
    );
    return result != null;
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
      var counter = DateTime.now().microsecondsSinceEpoch;
      for (final entry in photos.entries) {
        String name;
        do { name = 'photo_${counter++}.${entry.key.split('.').last}'; }
        while (await File('${root.path}/$name').exists());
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
