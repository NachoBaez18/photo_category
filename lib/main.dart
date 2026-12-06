import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'library_store.dart';
import 'backup_service.dart';

ThemeData photoTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF6954AD), brightness: brightness);
  return ThemeData(useMaterial3: true, colorScheme: scheme,
    scaffoldBackgroundColor: brightness == Brightness.light ? const Color(0xFFF8F7FC) : scheme.surface,
    appBarTheme: AppBarTheme(backgroundColor: brightness == Brightness.light ? const Color(0xFFF8F7FC) : scheme.surface, elevation: 0, scrolledUnderElevation: 0),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: scheme.surfaceContainerHighest, border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary, shape: const StadiumBorder()),
  );
}
void main() => runApp(const PhotoApp());
class PhotoApp extends StatelessWidget {
  const PhotoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Photo Category', debugShowCheckedModeBanner: false,
    locale: const Locale('es'), supportedLocales: const [Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: photoTheme(Brightness.light),
    darkTheme: photoTheme(Brightness.dark),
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
  final icons = [Icons.folder, Icons.favorite, Icons.work, Icons.flight, Icons.description, Icons.pets, Icons.restaurant, Icons.school, Icons.card_giftcard, Icons.child_friendly, Icons.celebration, Icons.local_florist, Icons.business_center, Icons.business, Icons.water_drop, Icons.wine_bar, Icons.church, Icons.cake, Icons.favorite_border, Icons.volunteer_activism, Icons.toys, Icons.stars, Icons.auto_awesome, Icons.local_florist_outlined, Icons.emoji_events, Icons.music_note, Icons.diamond, Icons.rocket_launch, Icons.pets_outlined, Icons.child_care, Icons.campaign, Icons.storefront, Icons.handshake, Icons.local_cafe, Icons.shopping_bag, Icons.photo_camera];
  Directory? root;
  LibraryStore? store;
  String? active;
  final selected = <String>{};
  String query = '';
  DateTimeRange? dateFilter;
  final palette = [Colors.indigo, Colors.teal, Colors.pink, Colors.orange, Colors.blue, Colors.purple, Colors.green, Colors.brown];
  bool newestFirst = true;
  List<Map<String,dynamic>> get visibleCategories => categories.where((c) => (c['name'] as String).toLowerCase().contains(query.toLowerCase())).toList();
  List<dynamic> get visiblePhotos {
    final filtered = photos.where((n) {
      final range = dateFilter;
      if (range == null) return true;
      final stamp = int.tryParse((n as String).split('.').first.split('_').last);
      if (stamp == null) return false;
      final date = DateUtils.dateOnly(DateTime.fromMicrosecondsSinceEpoch(stamp));
      return !date.isBefore(range.start) && !date.isAfter(range.end);
    }).toList();
    return newestFirst ? filtered.reversed.toList() : filtered;
  }
  Future<void> filterDates() async {
    final range = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime.now(), initialDateRange: dateFilter);
    if (range != null && mounted) setState(() { dateFilter = range; selected.clear(); });
  }
  Future<void> storageInfo() async {
    await run(() async {
      var bytes = 0;
      var count = 0;
      for (final c in categories) {
        for (final n in (c['photos'] as List).cast<String>()) {
          final file = File(pathFor(n));
          if (await file.exists()) { bytes += await file.length(); count++; }
        }
      }
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(title: const Text('Almacenamiento de fotos'), content: Text('$count fotografías · ${(bytes / 1048576).toStringAsFixed(2)} MB'), actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar'))]));
    });
  }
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
    if (mounted) {
      setState(() => busy = false);
      if (error == null) {
        final marker = File(pathFor('tutorial_v1.done'));
        if (!await marker.exists() && mounted) await showTutorial();
      }
    }
  }
  Future<void> showTutorial() async {
    final steps = <(IconData, String, String)>[
      (Icons.folder_open, 'Organiza tus trabajos', 'Crea categorías con nombres, iconos y colores. Por ejemplo: Baby shower, Bautismo o Bouquets.'),
      (Icons.add_a_photo, 'Agrega fotografías', 'Abre una categoría y utiliza la cámara o importa varias fotos de la galería. Se guardan copias privadas sin compresión adicional.'),
      (Icons.touch_app, 'Selecciona y comparte', 'Mantén presionada una fotografía para seleccionar varias. Puedes compartirlas, moverlas a otra categoría o eliminar las copias.'),
      (Icons.date_range, 'Encuentra tus fotos', 'Busca categorías por nombre y filtra las fotografías por fecha de incorporación.'),
      (Icons.archive_outlined, 'Protege tus recuerdos', 'Exporta un respaldo ZIP desde el menú principal y guárdalo fuera de la aplicación. Restaurarlo reemplaza la biblioteca actual.'),
    ];
    var index = 0;
    final done = await showDialog<bool>(context: context, barrierDismissible: false, builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
      final step = steps[index];
      return AlertDialog(
        title: Text(step.$2),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(step.$1, size: 64, color: Theme.of(ctx).colorScheme.primary),
          const SizedBox(height: 20), Text(step.$3),
          const SizedBox(height: 20), LinearProgressIndicator(value: (index + 1) / steps.length),
          const SizedBox(height: 8), Text('${index + 1} de ${steps.length}'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx,true), child: const Text('Omitir')),
          if (index > 0) TextButton(onPressed: () => update(() => index--), child: const Text('Anterior')),
          FilledButton(onPressed: () { if (index == steps.length - 1) { Navigator.pop(ctx,true); } else { update(() => index++); } }, child: Text(index == steps.length - 1 ? 'Empezar' : 'Siguiente')),
        ],
      );
    }));
    if (done == true) {
      try { await File(pathFor('tutorial_v1.done')).writeAsString('1', flush: true); }
      on FileSystemException { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo guardar la preferencia del tutorial'))); }
    }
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
    int color = category?['color'] as int? ?? 0;
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (ctx) => StatefulBuilder(builder: (ctx, update) => Scaffold(
      appBar: AppBar(title: Text(category == null ? 'Nueva categoría' : 'Editar categoría')),
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: [
        TextField(controller: controller, maxLength: 60, decoration: const InputDecoration(labelText: 'Nombre de categoría')),
        const SizedBox(height: 20), Text('Icono', style: Theme.of(ctx).textTheme.titleLarge),
        Wrap(spacing: 8, runSpacing: 8, children: List.generate(icons.length, (i) => ChoiceChip(label: Icon(icons[i], color: palette[color]), selected: chosen == i, onSelected: (_) => update(() => chosen = i)))),
        const SizedBox(height: 24), Text('Color', style: Theme.of(ctx).textTheme.titleLarge),
        Wrap(spacing: 8, runSpacing: 8, children: List.generate(palette.length, (i) => ChoiceChip(label: Icon(Icons.circle, color: palette[i]), selected: color == i, onSelected: (_) => update(() => color = i)))),
        const SizedBox(height: 28),
        FilledButton(onPressed: () { if (controller.text.trim().isNotEmpty) Navigator.pop(ctx,true); }, child: const Text('Guardar categoría')),
      ])),
    ))));
    final name = controller.text.trim(); controller.dispose();
    if (ok != true || !mounted) return;
    await run(() async {
      if (category == null) { categories.add({'id': DateTime.now().microsecondsSinceEpoch.toString(), 'name': name, 'icon': chosen, 'color': color, 'photos': <String>[]}); }
      else { category['name'] = name; category['icon'] = chosen; category['color'] = color; }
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
    final names = selected.isEmpty ? visiblePhotos.cast<String>() : selected.toList();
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
      final mode = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Restaurar respaldo'),
        content: Text('El respaldo contiene ${backup.categories.length} categorías y ${backup.photos.length} fotos. Puedes agregarlas sin borrar las actuales o reemplazar toda la biblioteca.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')), TextButton(onPressed: () => Navigator.pop(ctx,'replace'), child: const Text('Reemplazar todo')), FilledButton(onPressed: () => Navigator.pop(ctx,'merge'), child: const Text('Agregar'))],
      ));
      if (mode == null) return;
      if (mode == 'replace' && !await confirm('Se eliminarán las categorías y fotos actuales al restaurar. ¿Continuar?')) return;
      final old = (mode == 'replace' ? categories : <Map<String,dynamic>>[]).expand((c) => (c['photos'] as List).cast<String>()).toList();
      final created = await backup.stage(root!);
      final next = mode == 'replace' ? backup.categories : [...categories, ...backup.categories];
      if (mode == 'merge') {
        final ids = categories.map((c) => c['id']).toSet();
        var stamp = DateTime.now().microsecondsSinceEpoch;
        for (final c in backup.categories) {
          while (ids.contains(c['id'])) { c['id'] = (stamp++).toString(); }
          ids.add(c['id']);
        }
      }
      try { await store!.save(next); }
      catch (_) {
        for (final name in created) { await File(pathFor(name)).delete(); }
        rethrow;
      }
      categories.clear(); categories.addAll(next); active = null; selected.clear(); dateFilter = null;
      for (final name in old) {
        try { final file = File(pathFor(name)); if (await file.exists()) await file.delete(); } on FileSystemException { /* Keep orphan rather than risk restored data. */ }
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Respaldo restaurado')));
    });
  }
  @override
  Widget build(BuildContext context) {
    final c = current;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: c == null ? null : IconButton(icon: const Icon(Icons.arrow_back), onPressed: busy ? null : () => setState(() { active = null; selected.clear(); dateFilter = null; })),
        title: c == null ? Row(children: [
          Container(width: 42, height: 42, padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: const Color(0xFF29263D), borderRadius: BorderRadius.circular(12)), child: const Column(children: [
            Expanded(child: Row(children: [Expanded(child: Icon(Icons.image, color: Color(0xFFC7B6F4), size: 13)), Expanded(child: Icon(Icons.circle, color: Color(0xFFF4BBD0), size: 13))])),
            Expanded(child: Row(children: [Expanded(child: Icon(Icons.add, color: Color(0xFFA9DCCD), size: 13)), Expanded(child: Icon(Icons.image, color: Color(0xFFF5D59C), size: 13))])),
          ])),
          const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Photo Category', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20)), Text('Tu galería, organizada.', style: Theme.of(context).textTheme.bodySmall)])),
        ]) : null,
        toolbarHeight: 72,
        actions: [PopupMenuButton<String>(enabled: !busy && error == null, onSelected: (v) {
          switch (v) {
            case 'help': showTutorial(); break;
            case 'storage': storageInfo(); break;
            case 'export': exportBackup(c); break;
            case 'restore': restoreBackup(); break;
            case 'date': filterDates(); break;
            case 'clearDate': setState(() { dateFilter = null; selected.clear(); }); break;
            case 'sort': setState(() => newestFirst = !newestFirst); break;
          }
        }, itemBuilder: (_) => c == null ? const [
          PopupMenuItem(value: 'help', child: Text('Cómo usar la aplicación')),
          PopupMenuItem(value: 'storage', child: Text('Almacenamiento')),
          PopupMenuItem(value: 'export', child: Text('Exportar respaldo')),
          PopupMenuItem(value: 'restore', child: Text('Restaurar respaldo')),
        ] : [
          PopupMenuItem(value: dateFilter == null ? 'date' : 'clearDate', child: Text(dateFilter == null ? 'Filtrar por fecha' : 'Quitar filtro de fecha')),
          const PopupMenuItem(value: 'sort', child: Text('Cambiar orden de fotos')),
          const PopupMenuItem(value: 'export', child: Text('Exportar categoría')),
        ])],
      ),
      body: error != null ? Center(child: Text(error!)) : busy ? const Center(child: CircularProgressIndicator()) : c == null ?
        Column(children: [
          Container(margin: const EdgeInsets.fromLTRB(16,8,16,12), padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: scheme.surfaceContainerLow, borderRadius: BorderRadius.circular(24)), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Categorías'), Text('${categories.length}', style: Theme.of(context).textTheme.headlineMedium)])),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Fotografías'), Text('${categories.fold<int>(0, (n, item) => n + (item['photos'] as List).length)}', style: Theme.of(context).textTheme.headlineMedium)])),
            Icon(Icons.collections_outlined, color: scheme.primary, size: 32),
          ])),
          Padding(padding: const EdgeInsets.fromLTRB(16,8,16,4), child: TextFormField(initialValue: query, onChanged: (v) => setState(() => query = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar categorías...'))),
          Padding(padding: const EdgeInsets.fromLTRB(16,12,16,0), child: Align(alignment: Alignment.centerLeft, child: Text('Mis categorías', style: Theme.of(context).textTheme.titleLarge))),
          Expanded(child: visibleCategories.isEmpty ? Center(child: Text(query.isEmpty ? 'Crea tu primera categoría' : 'No hay categorías que coincidan')) : GridView.builder(padding: const EdgeInsets.all(16), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.85), itemCount: visibleCategories.length, itemBuilder: (ctx,i) {
          final item = visibleCategories[i];
          final tint = palette[(item['color'] as int? ?? 0).clamp(0, palette.length - 1).toInt()];
          return Card(elevation: 0, color: Color.alphaBlend(tint.withValues(alpha: 0.13), scheme.surface), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)), clipBehavior: Clip.antiAlias, child: InkWell(onTap: () => setState(() { active = item['id'] as String; dateFilter = null; selected.clear(); }), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Container(width: 44, height: 44, decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(14)), child: Icon(icons[item['icon'] as int], size: 26, color: tint)), const Spacer(), PopupMenuButton<String>(onSelected: (v) { if(v == 'edit') { edit(item); } else { removeCategory(item); } }, itemBuilder: (_) => const [PopupMenuItem(value:'edit',child:Text('Editar')),PopupMenuItem(value:'delete',child:Text('Eliminar'))])]),
            const Spacer(), Text(item['name'] as String, maxLines: 3, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium), Text('${(item['photos'] as List).length} fotos'),
          ]))));
        }))]) : Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16,0,16,12), child: Row(children: [Container(width: 54, height: 54, decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(18)), child: Icon(icons[c['icon'] as int], color: palette[(c['color'] as int? ?? 0).clamp(0, palette.length - 1).toInt()], size: 30)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(c['name'] as String, style: Theme.of(context).textTheme.headlineSmall), Text('${photos.length} fotografías')]))])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (selected.isEmpty) ActionChip(avatar: const Icon(Icons.calendar_today, size: 18), label: Text(dateFilter == null ? 'Fecha' : 'Quitar filtro'), onPressed: dateFilter == null ? filterDates : () => setState(() { dateFilter = null; selected.clear(); })),
            if (selected.isEmpty) ActionChip(avatar: const Icon(Icons.sort, size: 18), label: const Text('Ordenar'), onPressed: () => setState(() => newestFirst = !newestFirst)),
            if (selected.isNotEmpty) Text('${selected.length} seleccionadas'),
            IconButton(tooltip: 'Seleccionar todo', onPressed: () => setState(() => selected.addAll(visiblePhotos.cast<String>())), icon: const Icon(Icons.select_all)),
            IconButton(tooltip: 'Compartir', onPressed: share, icon: const Icon(Icons.share)),
            if (selected.isNotEmpty && categories.length > 1) IconButton(tooltip: 'Mover', onPressed: moveSelected, icon: const Icon(Icons.drive_file_move_outline)),
            if (selected.isNotEmpty) IconButton(tooltip: 'Eliminar', onPressed: removePhotos, icon: const Icon(Icons.delete_outline)),
            if (selected.isNotEmpty) IconButton(tooltip: 'Cancelar selección', onPressed: () => setState(selected.clear), icon: const Icon(Icons.close)),
          ])),
          Expanded(child: visiblePhotos.isEmpty ? Center(child: Text(dateFilter == null ? 'Agrega fotografías a esta categoría' : 'No hay fotos en estas fechas')) : GridView.builder(padding: const EdgeInsets.all(8), gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4), itemCount: visiblePhotos.length, itemBuilder: (ctx,i) {
          final name = visiblePhotos[i] as String;
          void toggle() => setState(() { if (!selected.add(name)) selected.remove(name); });
          return ClipRRect(borderRadius: BorderRadius.circular(12), child: GestureDetector(onLongPress: toggle, onTap: () { if (selected.isNotEmpty) { toggle(); } else { Navigator.push(context, MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar(), body: Center(child: InteractiveViewer(child: Image.file(File(pathFor(name)))))))); } }, child: Stack(fit: StackFit.expand, children: [
            Image.file(File(pathFor(name)), fit: BoxFit.cover, cacheWidth: 400, errorBuilder: (_,__,___) => const Icon(Icons.broken_image)),
            if (selected.contains(name)) const Align(alignment: Alignment.topRight, child: Icon(Icons.check_circle, color: Colors.lightBlueAccent)),
          ])));
        }))]),
      floatingActionButton: busy || error != null ? null : FloatingActionButton.extended(onPressed: c == null ? () => edit() : () => showModalBottomSheet<void>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Tomar fotografía'), onTap: () { Navigator.pop(ctx); add(true); }),
        ListTile(leading: const Icon(Icons.photo_library), title: const Text('Importar desde galería'), onTap: () { Navigator.pop(ctx); add(false); }),
      ]))), icon: const Icon(Icons.add), label: Text(c == null ? 'Nueva categoría' : 'Agregar fotos')),
    );
  }
}
