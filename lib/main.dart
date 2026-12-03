import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

const kBlue = Color(0xFF2F6BFF);

String fmtSize(int b) => b < 1024 * 1024
    ? '${(b / 1024).round()} ك.ب'
    : '${(b / 1048576).toStringAsFixed(1)} م.ب';

String fmtDate(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day}/${d.month}/${d.year}';
}

// ---------------------------------------------------------------- data

class PdfItem {
  String path, name;
  int size, added, opened;
  bool fav;
  PdfItem({
    required this.path,
    required this.name,
    required this.size,
    required this.added,
    this.opened = 0,
    this.fav = false,
  });
  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'size': size,
        'added': added,
        'opened': opened,
        'fav': fav,
      };
  factory PdfItem.fromJson(Map<String, dynamic> j) => PdfItem(
        path: j['path'],
        name: j['name'],
        size: j['size'],
        added: j['added'],
        opened: j['opened'] ?? 0,
        fav: j['fav'] ?? false,
      );
}

class Library extends ChangeNotifier {
  List<PdfItem> items = [];
  bool dark = true;
  late SharedPreferences _p;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    dark = _p.getBool('dark') ?? true;
    final raw = _p.getString('items');
    if (raw != null) {
      items = (jsonDecode(raw) as List)
          .map((e) => PdfItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      items.removeWhere((e) => !File(e.path).existsSync());
    }
  }

  void _save() {
    _p.setString('items', jsonEncode(items.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  void setDark(bool v) {
    dark = v;
    _p.setBool('dark', v);
    notifyListeners();
  }

  Future<int> addFiles() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: true,
    );
    if (r == null) return 0;
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/pdfs');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    var n = 0;
    for (final f in r.files) {
      if (f.path == null) continue;
      final id = DateTime.now().microsecondsSinceEpoch;
      final dest = '${dir.path}/$id.pdf';
      await File(f.path!).copy(dest);
      items.add(PdfItem(
        path: dest,
        name: f.name,
        size: f.size,
        added: DateTime.now().millisecondsSinceEpoch,
      ));
      n++;
    }
    _save();
    return n;
  }

  void toggleFav(PdfItem i) {
    i.fav = !i.fav;
    _save();
  }

  void touch(String path) {
    for (final i in items) {
      if (i.path == path) i.opened = DateTime.now().millisecondsSinceEpoch;
    }
    _save();
  }

  void rename(PdfItem i, String name) {
    i.name = name.toLowerCase().endsWith('.pdf') ? name : '$name.pdf';
    _save();
  }

  Future<void> remove(PdfItem i) async {
    try {
      await File(i.path).delete();
    } catch (_) {}
    items.remove(i);
    _save();
  }

  String nameOf(String? path) {
    for (final i in items) {
      if (i.path == path) return i.name;
    }
    return 'اختر ملفاً';
  }
}

// ---------------------------------------------------------------- app

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final lib = Library();
  await lib.load();
  runApp(App(lib));
}

class App extends StatelessWidget {
  final Library lib;
  const App(this.lib, {super.key});

  ThemeData _theme(Brightness b) => ThemeData(
        useMaterial3: true,
        brightness: b,
        colorSchemeSeed: kBlue,
        splashFactory: InkRipple.splashFactory,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: <TargetPlatform, PageTransitionsBuilder>{
            TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          },
        ),
        scaffoldBackgroundColor: b == Brightness.dark
            ? const Color(0xFF0E1224)
            : const Color(0xFFEFF2FA),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'PDF Duo',
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: lib.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: HomePage(lib),
      ),
    );
  }
}

// ---------------------------------------------------------------- home

class HomePage extends StatefulWidget {
  final Library lib;
  const HomePage(this.lib, {super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  int sort = 0;
  bool searching = false;
  String query = '';
  bool selecting = false;
  final Set<String> selected = {};

  static const titles = ['المستندات', 'الأخيرة', 'المفضلة', 'الأدوات'];
  static const sortNames = ['الأحدث', 'الاسم', 'الحجم'];

  Library get lib => widget.lib;

  void _snack(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(t)));

  List<PdfItem> _visible() {
    var l = List<PdfItem>.from(lib.items);
    if (tab == 1) l = l.where((i) => i.opened > 0).toList();
    if (tab == 2) l = l.where((i) => i.fav).toList();
    if (query.isNotEmpty) {
      l = l
          .where((i) => i.name.toLowerCase().contains(query.toLowerCase()))
          .toList();
    }
    if (tab == 1) {
      l.sort((a, b) => b.opened.compareTo(a.opened));
    } else if (sort == 1) {
      l.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else if (sort == 2) {
      l.sort((a, b) => b.size.compareTo(a.size));
    } else {
      l.sort((a, b) => b.added.compareTo(a.added));
    }
    return l;
  }

  void _openReader(List<String?> paths) {
    for (final p in paths) {
      if (p != null) lib.touch(p);
    }
    setState(() {
      selecting = false;
      selected.clear();
    });
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReaderPage(lib: lib, initial: paths),
      ),
    );
  }

  Future<void> _add() async {
    final n = await lib.addFiles();
    if (n > 0 && mounted) _snack('تمت إضافة $n ملف');
  }

  void _toggleSel(PdfItem i) {
    if (selected.contains(i.path)) {
      setState(() {
        selected.remove(i.path);
        if (selected.isEmpty) selecting = false;
      });
    } else if (selected.length >= 2) {
      _snack('الحد الأقصى ملفان');
    } else {
      setState(() => selected.add(i.path));
    }
  }

  Future<void> _menu(String v, PdfItem i) async {
    if (v == 'fav') lib.toggleFav(i);
    if (v == 'del') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('حذف الملف؟'),
          content: Text(i.name),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('حذف')),
          ],
        ),
      );
      if (ok == true) await lib.remove(i);
    }
    if (v == 'rename') {
      final t = TextEditingController(text: i.name);
      final n = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('إعادة تسمية'),
          content: TextField(controller: t, autofocus: true),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(c, t.text.trim()),
                child: const Text('حفظ')),
          ],
        ),
      );
      if (n != null && n.isNotEmpty) lib.rename(i, n);
    }
  }

  Widget _header(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          8, MediaQuery.of(context).padding.top + 4, 8, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                color: Colors.white,
                tooltip: lib.dark ? 'الوضع الفاتح' : 'الوضع الداكن',
                icon: Icon(lib.dark ? Icons.light_mode : Icons.dark_mode),
                onPressed: () => lib.setDark(!lib.dark),
              ),
              const Spacer(),
              IconButton(
                color: Colors.white,
                icon: Icon(searching ? Icons.close : Icons.search),
                onPressed: () => setState(() {
                  searching = !searching;
                  query = '';
                }),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: searching
                ? TextField(
                    autofocus: true,
                    style: const TextStyle(color: Colors.white),
                    onChanged: (v) => setState(() => query = v),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن ملف',
                      hintStyle: const TextStyle(color: Color(0xB3FFFFFF)),
                      filled: true,
                      fillColor: const Color(0x33FFFFFF),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  )
                : Text(
                    titles[tab],
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _thumb() {
    return Container(
      width: 46,
      height: 58,
      decoration: BoxDecoration(
        color: const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.picture_as_pdf, color: Color(0xFFE53935)),
          Text('PDF',
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFE53935))),
        ],
      ),
    );
  }

  Widget _tile(PdfItem i) {
    return ListTile(
      onTap: () => selecting ? _toggleSel(i) : _openReader([i.path]),
      onLongPress: () {
        if (!selecting) {
          setState(() {
            selecting = true;
            selected.add(i.path);
          });
        }
      },
      leading: _thumb(),
      title: Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('${fmtSize(i.size)} · ${fmtDate(i.added)}'),
      trailing: selecting
          ? Checkbox(
              value: selected.contains(i.path),
              onChanged: (_) => _toggleSel(i),
            )
          : PopupMenuButton<String>(
              onSelected: (v) => _menu(v, i),
              itemBuilder: (_) => [
                PopupMenuItem(
                    value: 'fav',
                    child: Text(
                        i.fav ? 'إزالة من المفضلة' : 'إضافة للمفضلة')),
                const PopupMenuItem(
                    value: 'rename', child: Text('إعادة تسمية')),
                const PopupMenuItem(value: 'del', child: Text('حذف')),
              ],
            ),
    );
  }

  Widget _filesBody(List<PdfItem> list) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(
            children: [
              if (tab != 1)
                PopupMenuButton<int>(
                  onSelected: (v) => setState(() => sort = v),
                  itemBuilder: (_) => [
                    for (var k = 0; k < sortNames.length; k++)
                      PopupMenuItem(value: k, child: Text(sortNames[k])),
                  ],
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${list.length} ملف · ${sortNames[sort]}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                )
              else
                Text('${list.length} ملف',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              const Spacer(),
              IconButton(
                tooltip: 'تحديد',
                icon: Icon(selecting ? Icons.close : Icons.checklist),
                onPressed: () => setState(() {
                  selecting = !selecting;
                  selected.clear();
                }),
              ),
              IconButton(
                tooltip: 'إضافة ملف',
                icon: const Icon(Icons.note_add_outlined),
                onPressed: _add,
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.folder_open, size: 64),
                      const SizedBox(height: 8),
                      Text(tab == 0 ? 'لا توجد ملفات بعد' : 'لا يوجد شيء هنا'),
                      if (tab == 0) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _add,
                          icon: const Icon(Icons.add),
                          label: const Text('إضافة ملف PDF'),
                        ),
                      ],
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 100),
                  itemCount: list.length,
                  itemBuilder: (_, k) => _tile(list[k]),
                ),
        ),
      ],
    );
  }

  Widget _toolCard(IconData icon, String title, String sub, VoidCallback f) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: ListTile(
        onTap: f,
        leading: CircleAvatar(
            backgroundColor: kBlue, child: Icon(icon, color: Colors.white)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(sub),
      ),
    );
  }

  Widget _tools() {
    return ListView(
      padding: const EdgeInsets.only(top: 12),
      children: [
        _toolCard(Icons.splitscreen, 'عرض ملفين معاً',
            'افتح ملفين PDF في نفس الوقت', () => _openReader([null, null])),
        _toolCard(Icons.note_add, 'إضافة ملفات',
            'أضف ملفات PDF من الجهاز إلى المكتبة', _add),
        Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SwitchListTile(
            secondary: const Icon(Icons.dark_mode),
            title: const Text('الوضع الداكن'),
            subtitle: const Text('لا يغيّر ألوان صفحات الـ PDF'),
            value: lib.dark,
            onChanged: lib.setDark,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheet = isDark ? const Color(0xFF171B2E) : Colors.white;
    final list = tab == 3 ? <PdfItem>[] : _visible();

    Widget? fab;
    if (selecting) {
      fab = FloatingActionButton.extended(
        onPressed: selected.isEmpty
            ? null
            : () => _openReader(selected.toList()),
        icon: const Icon(Icons.open_in_new),
        label: Text(selected.length == 2 ? 'فتح الملفين معاً' : 'فتح'),
      );
    } else if (tab != 3) {
      fab = FloatingActionButton(
        onPressed: _add,
        child: const Icon(Icons.add),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          Container(
            height: 280,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? const [Color(0xFF22397F), Color(0xFF0E1224)]
                    : const [Color(0xFF2F6BFF), Color(0xFFEFF2FA)],
              ),
            ),
          ),
          Column(
            children: [
              _header(context),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: sheet,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: tab == 3 ? _tools() : _filesBody(list),
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: fab,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() {
          tab = v;
          selecting = false;
          selected.clear();
        }),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'الرئيسية'),
          NavigationDestination(
              icon: Icon(Icons.history), label: 'الأخيرة'),
          NavigationDestination(
              icon: Icon(Icons.star_border),
              selectedIcon: Icon(Icons.star),
              label: 'المفضلة'),
          NavigationDestination(
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view),
              label: 'الأدوات'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- reader

Future<String?> pickFromLibrary(BuildContext context, Library lib) {
  return showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: const Text('من الجهاز'),
            onTap: () async {
              final n = await lib.addFiles();
              if (!ctx.mounted) return;
              Navigator.pop(ctx, n > 0 ? lib.items.last.path : null);
            },
          ),
          const Divider(height: 1),
          for (final i in lib.items)
            ListTile(
              leading: const Icon(Icons.picture_as_pdf,
                  color: Color(0xFFE53935)),
              title:
                  Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(fmtSize(i.size)),
              onTap: () => Navigator.pop(ctx, i.path),
            ),
        ],
      ),
    ),
  );
}

class ReaderPage extends StatefulWidget {
  final Library lib;
  final List<String?> initial;
  const ReaderPage({super.key, required this.lib, required this.initial});
  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late List<String?> paths = List<String?>.of(widget.initial);
  bool side = false;

  Future<void> _pick(int idx) async {
    final p = await pickFromLibrary(context, widget.lib);
    if (p != nul