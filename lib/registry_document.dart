import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'registry_data.dart';

const _bucket = 'registry-documents';
const _maxBytes = 5 * 1024 * 1024;

enum _DocumentFormat {
  pdf('pdf', 'application/pdf'),
  docx(
    'docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  jpeg('jpg', 'image/jpeg'),
  png('png', 'image/png');

  const _DocumentFormat(this.extension, this.mimeType);
  final String extension;
  final String mimeType;

  static _DocumentFormat? detect(Uint8List bytes) {
    bool startsWith(List<int> signature) =>
        bytes.length >= signature.length &&
        List.generate(
          signature.length,
          (index) => bytes[index] == signature[index],
        ).every((match) => match);

    if (startsWith([37, 80, 68, 70, 45])) return pdf;
    if (startsWith([80, 75, 3, 4])) {
      final contents = String.fromCharCodes(bytes);
      if (contents.contains('[Content_Types].xml') &&
          contents.contains('word/document.xml')) {
        return docx;
      }
    }
    if (startsWith([255, 216, 255])) return jpeg;
    if (startsWith([137, 80, 78, 71, 13, 10, 26, 10])) return png;
    return null;
  }
}

class RegistryUpload {
  RegistryUpload._(this.name, this.bytes, this._format);

  final String name;
  final Uint8List bytes;
  final _DocumentFormat _format;

  static Future<RegistryUpload?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['docx', 'pdf'],
    );
    final file = result?.files.single;
    if (file == null) return null;
    final path = file.path;
    if (path == null || file.size > _maxBytes) {
      throw const FormatException('Choose a DOCX or PDF up to 5 MB.');
    }
    final bytes = await File(path).readAsBytes();
    final format = _DocumentFormat.detect(bytes);
    if (bytes.length > _maxBytes ||
        (format != _DocumentFormat.docx && format != _DocumentFormat.pdf)) {
      throw const FormatException('Choose a valid DOCX or PDF up to 5 MB.');
    }
    return RegistryUpload._(file.name, bytes, format!);
  }

  Future<void> save(RegistryStore store, String recordId) async {
    final parent = '${store.userId}/$recordId';
    final bucket = store.client?.storage.from(_bucket);
    if (bucket == null) {
      final directory = await getApplicationSupportDirectory();
      final file = File(
        '${directory.path}/registry-documents/$parent/document',
      );
      if (await file.exists()) return;
      await file.parent.create(recursive: true);
      final staged = File('${file.path}.tmp');
      await staged.writeAsBytes(bytes, flush: true);
      await staged.rename(file.path);
    } else {
      final existing = await bucket.list(
        path: parent,
        searchOptions: const SearchOptions(limit: 2),
      );
      if (existing.any((item) => item.name == 'document')) return;
      await bucket.uploadBinary(
        '$parent/document',
        bytes,
        fileOptions: FileOptions(
          contentType: _format.mimeType,
          cacheControl: '0',
        ),
      );
    }
  }
}

class RegistryDocument extends StatefulWidget {
  const RegistryDocument({
    super.key,
    required this.store,
    required this.record,
    required this.canAttach,
  });
  final RegistryStore store;
  final RegistryRecord record;
  final bool canAttach;

  @override
  State<RegistryDocument> createState() => _RegistryDocumentState();
}

class _RegistryDocumentState extends State<RegistryDocument> {
  bool _busy = false;
  bool _ready = false;
  bool _hasDocument = false;
  String? _error;

  String get _key => '${widget.record.author}/${widget.record.id}/document';
  String get _parent => '${widget.record.author}/${widget.record.id}';

  Future<File> _localFile() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/registry-documents/$_key');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bucket = widget.store.client?.storage.from(_bucket);
      final exists = bucket == null
          ? await (await _localFile()).exists()
          : (await bucket.list(
              path: _parent,
              searchOptions: const SearchOptions(limit: 2),
            )).any((item) => item.name == 'document');
      if (mounted) {
        setState(() {
          _hasDocument = exists;
          _ready = true;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Attachment status is unavailable. Tap Retry to check again.',
        );
      }
    }
  }

  Future<void> _attach() async {
    if (_busy || !widget.canAttach || _hasDocument) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      final picked = result?.files.single;
      if (picked == null) return;
      final path = picked.path;
      if (path == null || picked.size > _maxBytes) {
        throw const FormatException('Choose a document up to 5 MB.');
      }
      final data = await File(path).readAsBytes();
      final format = _DocumentFormat.detect(data);
      if (data.length > _maxBytes || format == null) {
        throw const FormatException(
          'Choose a valid PDF, JPG or PNG file up to 5 MB.',
        );
      }

      final bucket = widget.store.client?.storage.from(_bucket);
      if (bucket == null) {
        final file = await _localFile();
        if (await file.exists()) {
          throw const FormatException('This record already has an attachment.');
        }
        await file.parent.create(recursive: true);
        final staged = File('${file.path}.tmp');
        await staged.writeAsBytes(data, flush: true);
        await staged.rename(file.path);
      } else {
        await bucket.uploadBinary(
          _key,
          data,
          fileOptions: FileOptions(
            contentType: format.mimeType,
            cacheControl: '0',
          ),
        );
      }
      if (mounted) setState(() => _hasDocument = true);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      await _load();
      if (mounted && !_hasDocument) {
        setState(
          () => _error =
              'Could not attach the file. Check your connection and the record status.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bucket = widget.store.client?.storage.from(_bucket);
      final bytes = bucket == null
          ? await (await _localFile()).readAsBytes()
          : await bucket.download(_key);
      final format = _DocumentFormat.detect(bytes);
      if (format == null || bytes.length > _maxBytes) {
        throw const FormatException();
      }
      await FilePicker.platform.saveFile(
        dialogTitle: 'Save supporting document',
        fileName: '${widget.record.number}.${format.extension}',
        bytes: bytes,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save the supporting document.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 12),
      Text(
        'Supporting document',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (!_ready && _error == null)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: LinearProgressIndicator(),
        ),
      if (_ready && !_hasDocument)
        Text(
          widget.canAttach
              ? 'Optional · PDF, JPG or PNG up to 5 MB'
              : 'No document attached.',
        ),
      if (_ready && _hasDocument)
        OutlinedButton.icon(
          onPressed: _busy ? null : _save,
          icon: const Icon(Icons.download_outlined),
          label: const Text('Save attachment'),
        ),
      if (_ready && !_hasDocument && widget.canAttach)
        OutlinedButton.icon(
          onPressed: _busy ? null : _attach,
          icon: const Icon(Icons.attach_file),
          label: const Text('Attach document'),
        ),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) ...[
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        if (!_ready) TextButton(onPressed: _load, child: const Text('Retry')),
      ],
    ],
  );
}
