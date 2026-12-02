import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

void main() => runApp(const PdfDuoApp());

class PdfDuoApp extends StatefulWidget {
  const PdfDuoApp({super.key});
  @override
  State<PdfDuoApp> createState() => _PdfDuoAppState();
}

class _PdfDuoAppState extends State<PdfDuoApp> {
  bool dark = false;
  bool two = false;
  bool sideBySide = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'PDF Duo',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        colorSchemeSeed: Colors.indigo,
        scaffoldBackgroundColor: const Color(0xFFF4F5F9),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.indigo,
        scaffoldBackgroundColor: const Color(0xFF121212),
      ),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        appBar: AppBar(
          title: const Text('PDF Duo'),
          actions: [
            IconButton(
              tooltip: dark ? 'الوضع الفاتح' : 'الوضع الداكن',
              icon: Icon(dark ? Icons.light_mode : Icons.dark_mode),
              onPressed: () => setState(() => dark = !dark),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: 1,
                            icon: Icon(Icons.crop_portrait),
                            label: Text('ملف واحد'),
                          ),
                          ButtonSegment(
                            value: 2,
                            icon: Icon(Icons.splitscreen),
                            label: Text('ملفين'),
                          ),
                        ],
                        selected: {two ? 2 : 1},
                        onSelectionChanged: (s) =>
                            setState(() => two = s.first == 2),
                      ),
                    ),
                    if (two) ...[
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: sideBySide ? 'فوق بعض' : 'جنب بعض',
                        icon: Icon(sideBySide
                            ? Icons.view_agenda_outlined
                            : Icons.view_column_outlined),
                        onPressed: () =>
                            setState(() => sideBySide = !sideBySide),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Flex(
                  direction: sideBySide ? Axis.horizontal : Axis.vertical,
                  children: [
                    Expanded(child: PdfPane(key: const ValueKey('p1'))),
                    if (two) Expanded(child: PdfPane(key: const ValueKey('p2'))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PdfPane extends StatefulWidget {
  const PdfPane({super.key});
  @override
  State<PdfPane> createState() => _PdfPaneState();
}

class _PdfPaneState extends State<PdfPane> {
  Uint8List? bytes;
  String? name;
  PdfAnnotationMode mode = PdfAnnotationMode.none;
  final PdfViewerController _c = PdfViewerController();

  Future<void> _open() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );
    if (r != null && r.files.single.bytes != null) {
      setState(() {
        bytes = r.files.single.bytes;
        name = r.files.single.name;
        mode = PdfAnnotationMode.none;
      });
    }
  }

  Future<void> _save() async {
    final data = await _c.saveDocument();
    await FilePicker.platform.saveFile(
      fileName: 'edited_${name ?? 'document.pdf'}',
      bytes: Uint8List.fromList(data),
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم الحفظ')));
    }
  }

  void _setMode(PdfAnnotationMode m) {
    setState(() => mode = m);
    _c.annotationMode = m;
  }

  Widget _tool(IconData icon, String label, PdfAnnotationMode m) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ChoiceChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        selected: mode == m,
        showCheckmark: false,
        onSelected: (_) => _setMode(m),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 0),
            child: Row(
              children: [
                Icon(Icons.picture_as_pdf, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name ?? 'لم يتم اختيار ملف',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'فتح ملف',
                  icon: const Icon(Icons.folder_open),
                  onPressed: _open,
                ),
                IconButton(
                  tooltip: 'حفظ',
                  icon: const Icon(Icons.save_alt),
                  onPressed: bytes == null ? null : _save,
                ),
              ],
            ),
          ),
          if (bytes != null)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  _tool(Icons.pan_tool_alt, 'تصفح', PdfAnnotationMode.none),
                  _tool(Icons.highlight, 'تظليل', PdfAnnotationMode.highlight),
                  _tool(Icons.format_underlined, 'تسطير',
                      PdfAnnotationMode.underline),
                  _tool(Icons.strikethrough_s, 'شطب',
                      PdfAnnotationMode.strikethrough),
                  _tool(Icons.sticky_note_2, 'ملاحظة',
                      PdfAnnotationMode.stickyNote),
                ],
              ),
            ),
          const Divider(height: 8),
          Expanded(
            child: bytes == null
                ? Center(
                    child: FilledButton.icon(
                      onPressed: _open,
                      icon: const Icon(Icons.add),
                      label: const Text('افتح ملف PDF'),
                    ),
                  )
                : SfPdfViewer.memory(
                    bytes!,
                    key: ValueKey(bytes),
                    controller: _c,
                  ),
          ),
        ],
      ),
    );
  }
}
