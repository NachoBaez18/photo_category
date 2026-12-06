import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'library_store.dart';
import 'backup_service.dart';

void main() => runApp(const PhotoApp());
class PhotoApp extends StatelessWidget {
  const PhotoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Photo Category', debugShowCheckedModeBanner: false,
    locale: const Locale('es'), supportedLocales: const [Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
    darkTheme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.dark, useMaterial3: true),
    home: const LibraryPage(),
  );
}
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}
class _LibraryPageState extends State<LibraryPage> {
  final categories = <Map<String,dynamic>>[];
  final icons = [Icons.folder, Icons.favorite, Icons.work, Icons.flight, Icons.description, Icons.pets, Icons.restaurant, Icons.school];
  Directory? root;
  LibraryStore? store;
  String? active;
  final selected = <String>{};
  String query = '';
  bool newestFirst = true;
  List<Map<String,dynamic>> get visibleCategories => categories.where((c) => (c['name'] as String).toLowerCase().contains(query.toLowerCase())).toList();
  List<dynamic> get visiblePhotos => newestFirst ? photos.reversed.toList() : photos.toList();
  bool busy = true;
  String? error;
  @override
  void initState() { super.initState(); load(); }
  Future<void> load() async {
    try {
      root = await getApplicationDocumentsDirectory();
      store = LibraryStore(File('${root!.path}/library.sqlite'));
      categories.addAll(await store!.load(File('${root!.path}/library.json')));
    } catch (e) { error = 'No se pudo abrir la biblioteca: $e'; }
    if (mounted) setState(() => busy = false);
  }
  Future<void> save() async {
    await store!.save(categories);
  }
  Map<String,dynamic>? get current {
    for (final c in categories) { if (c['id'] == active) return c; }
    return null;
  }
  List<dynamic> get photos => current?['photos'] as List<dynamic>? ?? [];
  String pathFor(String name) => '${root!.path}/$name';
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try { await action(); } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> edit([Map<String,dynamic>? category]) async {
    final controller = TextEditingController(text: category?['name'] as String? ?? '');
    int chosen = category?['icon'] as int? ?? 0;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: Text(category == null ? 'Nueva categoría' : 'Editar categoría'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: controller, autofocus: true, maxLength: 60, decoration: const InputDecoration(labelText: 'Nombre')),
        Wrap(children: List.generate(icons.length, (i) => ChoiceChip(label: Icon(icons[i]), selected: chosen == i, onSelected: (_) => update(() => chosen = i)))),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')), FilledButton(onPressed: () { if (controller.text.trim().isNotEmpty) Navigator.pop(ctx, true); }, child: const Text('Guardar'))],
    )));
    final name = controller.text.trim(); controller.dispose();
    if (ok != true || !mounted) return;
    await run(() async {
      if (category == null) { categories.add({'id': DateTime.now().microsecondsSinceEpoch.toString(), 'name': name, 'icon': chosen, 'photos': <String>[]}); }
      else { category['name'] = name; category['icon'] = chosen; }
      await save();
    });
  }
  Future<void> add(bool camera) async {
    final target = current;
    if (target == null) return;
    await run(() async {
      final picker = ImagePicker();
      final List<XFile> files;
      if (camera) { final f = await picker.pickImage(source: ImageSource.camera); files = f == null ? [] : [f]; }
      else { files = await picker.pickMultiImage(); }
      for (final f in files) {
        final ext = f.name.contains('.') ? f.name.split('.').last.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '') : 'jpg';
        final name = 'photo_${DateTime.now().microsecondsSinceEpoch}.$ext';
        await File(f.path).copy(pathFor(name));
        (target['photos'] as List).add(name);
        await save();
      }
    });
  }
  Future<bool> confirm(String message) async => await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('Confirmar eliminación'), content: Text(message), actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Eliminar'))])) ?? false;
  Future<void> removePhotos() async {
    if (!await confirm('Eliminar ${selected.length} fotos de la aplicación? Los originales externos no se modifican.')) return;
    await run(() async {
      final names = selected.toList();
      photos.removeWhere(names.contains);
      await save();
      selected.clear();
      for (final n in names) { final f = File(pathFor(n)); if (await f.exists()) await f.delete(); }
    });
  }
  Future<void> removeCategory(Map<String,dynamic> c) async {
    if (!await confirm('Eliminar la categoría y sus copias de fotografías?')) return;
    await run(() async {
      categories.remove(c); await save();
      for (final n in c['photos'] as List) { final f = File(pathFor(n as String)); if (await f.exists()) await f.delete(); }
    });
  }
  Future<void> share() async {
    final names = selected.isEmpty ? photos.cast<String>() : selected.toList();
    if (names.isEmpty) return;
    await run(() async { await Share.shareXFiles(names.map((n) => XFile(pathFor(n))).toList()); });
  }
  Future<void> moveSelected() async {
    if (selected.isEmpty || current == null) return;
    final source = current!;
    final target = await showDialog<Map<String,dynamic>>(context: context, builder: (ctx) => SimpleDialog(
      title: const Text('Mover a categoría'),
      children: categories.where((c) => c != source).map((c) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx,c), child: Text(c['name'] as String))).toList(),
    ));
    if (target == null || !mounted) return;
    await run(() async {
      final names = selected.toList();
      final from = source['photos'] as List;
      final to = target['photos'] as List;
      final previous = List<dynamic>.of(from);
      from.removeWhere(names.contains);
      to.addAll(names);
      try { await save(); } catch (_) {
        from.clear(); from.addAll(previous); to.removeWhere(names.contains); rethrow;
      }
      selected.clear();
    });
  }
  Future<void> searchCategories() async {
    final result = await showDialog<String>(context: context, builder: (ctx) {
      var value = query;
      return AlertDialog(title: const Text('Buscar categorías'), content: TextFormField(initialValue: query, autofocus: true, onChanged: (v) => value = v, onFieldSubmitted: (v) => Navigator.pop(ctx,v), decoration: const InputDecoration(hintText: 'Nombre de categoría')), actions: [
        TextButton(onPressed: () => Navigator.pop(ctx,''), child: const Text('Limpiar')),
        FilledButton(onPressed: () => Navigator.pop(ctx,value), child: const Text('Buscar')),
      ]);
    });
    if (result != null && mounted) setState(() => query = result.trim());
  }
  Future<void> exportBackup([Map<String,dynamic>? category]) async {
    await run(() async {
      final saved = await BackupService.export(root!, category == null ? categories : [category]);
      if (saved && mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Respaldo guardado')));
    });
  }
  Future<void> restoreBackup() async {
    await run(() async {
      final backup = await BackupService.pick();
      if (backup == null || !mounted) return;
      final approved = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Restaurar respaldo'),
        content: Text('Se reemplazarán las categorías y fotos actuales por ${backup.categories.length} categorías y ${backup.photos.length} fotos del respaldo.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx,false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Restaurar'))],
      ));
      if (approved != true) return;
      final old = categories.expand((c) => (c['photos'] as List).cast<String>()).toList();
      final created = await backup.stage(root!);
      try { await store!.save(backup.categories); }
      catch (_) {
        for (final name in created) { await File(pathFor(name)).delete(); }
        rethrow;
      }
      categories.clear(); categories.addAll(backup.categories); active = null; selected.clear();
      for (final name in old) {
        try { final file = File(pathFor(name)); if (await file.exists()) await file.delete(); } on FileSystemException { /* Keep orphan rather than risk restored data. */ }
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Respaldo restaurado')));
    });
  }
  @override
  Widget build(BuildContext context) {
    final c = current;
    return Scaffold(
      appBar: AppBar(leading: c == null ? null : IconButton(icon: const Icon(Icons.arrow_back), onPressed: busy ? null : () => setState(() { active = null; selected.clear(); })), title: Text(c == null ? 'Mis categorías' : selected.isEmpty ? c['name'] as String : '${selected.length} seleccionadas'), actions: c == null ? [IconButton(tooltip: 'Buscar categorías', onPressed: busy ? null : searchCategories, icon: const Icon(Icons.search)), PopupMenuButton<String>(enabled: !busy && error == null, tooltip: 'Copias de seguridad', onSelected: (v) { if (v == 'export') { exportBackup(); } else { restoreBackup(); } }, itemBuilder: (_) => const [PopupMenuItem(value: 'export', child: Text('Exportar respaldo')), PopupMenuItem(value: 'restore', child: Text('Restaurar respaldo'))])] : [
        IconButton(tooltip: 'Cambiar orden de fotos', onPressed: busy ? null : () => setState(() => newestFirst = !newestFirst), icon: const Icon(Icons.sort)),
        if (selected.isNotEmpty && categories.length > 1) IconButton(tooltip: 'Mover seleccionadas', onPressed: busy ? null : moveSelected, icon: const Icon(Icons.drive_file_move_outline)),
        IconButton(tooltip: 'Exportar categoría', onPressed: busy ? null : () => exportBackup(c), icon: const Icon(Icons.archive_outlined)),
        IconButton(tooltip: 'Seleccionar todo', onPressed: busy ? null : () => setState(() => selected.addAll(photos.cast<String>())), icon: const Icon(Icons.select_all)),
        IconButton(tooltip: 'Compartir', onPressed: busy ? null : share, icon: const Icon(Icons.share)),
        if (selected.isNotEmpty) IconButton(tooltip: 'Eliminar', onPressed: busy ? null : removePhotos, icon: const Icon(Icons.delete_outline)),
      ]),
      body: error != null ? Center(child: Text(error!)) : busy ? const Center(child: CircularProgressIndicator()) : c == null ?
        visibleCategories.isEmpty ? Center(child: Text(query.isEmpty ? 'Crea tu primera categoría' : 'No hay categorías que coincidan')) : GridView.builder(padding: const EdgeInsets.all(16), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.25), itemCount: visibleCategories.length, itemBuilder: (ctx,i) {
          final item = visibleCategories[i];
          return Card(child: InkWell(onTap: () => setState(() => active = item['id'] as String), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Icon(icons[item['icon'] as int], size: 30), const Spacer(), PopupMenuButton<String>(onSelected: (v) { if(v == 'edit') { edit(item); } else { removeCategory(item); } }, itemBuilder: (_) => const [PopupMenuItem(value:'edit',child:Text('Editar')),PopupMenuItem(value:'delete',child:Text('Eliminar'))])]),
            const Spacer(), Text(item['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium), Text('${(item['photos'] as List).length} fotos'),
          ]))));
        }) : photos.isEmpty ? const Center(child: Text('Agrega fotografías a esta categoría')) : GridView.builder(padding: const EdgeInsets.all(8), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4), itemCount: photos.length, itemBuilder: (ctx,i) {
          final name = visiblePhotos[i] as String;
          void toggle() => setState(() { if (!selected.add(name)) selected.remove(name); });
          return GestureDetector(onLongPress: toggle, onTap: () { if (selected.isNotEmpty) { toggle(); } else { Navigator.push(context, MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar(), body: Center(child: InteractiveViewer(child: Image.file(File(pathFor(name)))))))); } }, child: Stack(fit: StackFit.expand, children: [
            Image.file(File(pathFor(name)), fit: BoxFit.cover, cacheWidth: 400, errorBuilder: (_,__,___) => const Icon(Icons.broken_image)),
            if (selected.contains(name)) const Align(alignment: Alignment.topRight, child: Icon(Icons.check_circle, color: Colors.lightBlueAccent)),
          ]));
        }),
      floatingActionButton: busy || error != null ? null : FloatingActionButton.extended(onPressed: c == null ? () => edit() : () => showModalBottomSheet<void>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Tomar fotografía'), onTap: () { Navigator.pop(ctx); add(true); }),
        ListTile(leading: const Icon(Icons.photo_library), title: const Text('Importar desde galería'), onTap: () { Navigator.pop(ctx); add(false); }),
      ]))), icon: const Icon(Icons.add), label: Text(c == null ? 'Categoría' : 'Fotos')),
    );
  }
}
