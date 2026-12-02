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
  bool sideBySide = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.light,
        colorSchemeSeed: Colors.blueGrey,
        scaffoldBackgroundColor: Colors.white,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.blueGrey,
        scaffoldBackgroundColor: Colors.black,
      ),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(
        appBar: AppBar(
          title: const Text('PDF Duo'),
          actions: [
            IconButton(
              tooltip: 'تغيير التقسيم',
              icon: Icon(sideBySide ? Icons.view_agenda : Icons.view_column),
              onPressed: () => setState(() => sideBySide = !sideBySide),
            ),
            IconButton(
              tooltip: 'أبيض / أسود',
              icon: Icon(dark ? Icons.light_mode : Icons.dark_mode),
              onPressed: () => setState(() => dark = !dark),
            ),
          ],
        ),
        body: Flex(
          direction: sideBySide ? Axis.horizontal : Axis.vertical,
          children: [
            Expanded(child: PdfPane(dark: dark)),
            Container(
              width: sideBySide ? 2 : null,
              height: sideBySide ? null : 2,
              color: Colors.grey,
            ),
            Expanded(child: PdfPane(dark: dark)),
          ],
        ),
      ),
    );
  }
}

class PdfPane extends StatefulWidget {
  final bool dark;
  const PdfPane({super.key, required this.dark});
  @override
  State<PdfPane> createState() => _PdfPaneState();
}

class _PdfPaneState extends State<PdfPane> {
  Uint8List? bytes;
  String name = 'document.pdf';
  final PdfViewerController _c = PdfViewerController();

  static const _invert = ColorFilter.matrix(<double>[
    -1, 0, 0, 0, 255,
    0, -1, 0, 0, 255,
    0, 0, -1, 0, 255,
    0, 0, 0, 1, 0,
  ]);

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
      });
    }
  }

  Future<void> _save() async {
    final data = await _c.saveDocument();
    await FilePicker.platform.saveFile(
      fileName: 'edited_$name',
      bytes: Uint8List.fromList(data),
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم الحفظ')));
    }
  }

  Widget _btn(IconData i, String tip, VoidCallback f) =>
      IconButton(icon: Icon(i), tooltip: tip, onPressed: f);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _btn(Icons.folder_open, 'فتح', _open),
              _btn(Icons.pan_tool_alt, 'تصفح',
                  () => _c.annotationMode = PdfAnnotationMode.none),
              _btn(Icons.highlight, 'تظليل',
                  () => _c.annotationMode = PdfAnnotationMode.highlight),
              _btn(Icons.format_underlined, 'تسطير',
                  () => _c.annotationMode = PdfAnnotationMode.underline),
              _btn(Icons.strikethrough_s, 'شطب',
                  () => _c.annotationMode = PdfAnnotationMode.strikethrough),
              _btn(Icons.sticky_note_2, 'ملاحظة نصية',
                  () => _c.annotationMode = PdfAnnotationMode.stickyNote),
              _btn(Icons.save, 'حفظ', _save),
            ],
          ),
        ),
        Expanded(
          child: bytes == null
              ? Center(
                  child: ElevatedButton.icon(
                    onPressed: _open,
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('افتح ملف PDF'),
                  ),
                )
              : ColorFiltered(
                  colorFilter: widget.dark
                      ? _invert
                      : const ColorFilter.mode(
                          Colors.transparent, BlendMode.dst),
                  child: SfPdfViewer.memory(
                    bytes!,
                    key: ValueKey(bytes),
                    controller: _c,
                  ),
                ),
        ),
      ],
    );
  }
}
