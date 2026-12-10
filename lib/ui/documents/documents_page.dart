import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:schuly_api/schuly_api.dart';

import '../../services/active_account_service.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../services/backbone/school_backbone.dart';
import '../../services/school_data_service.dart';
import '../../l10n/app_localizations.dart';

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  String? _downloadingId;

  static String _folderOf(AppLocalizations t, StudentDocumentDto d) {
    final cat = (d.category ?? '').trim();
    if (cat.toLowerCase().contains('zeugnis')) return t.docsReportCards;
    return cat.isEmpty ? t.docsOther : cat;
  }

  List<MapEntry<String, List<StudentDocumentDto>>> _folders(AppLocalizations t) {
    final docs = SchoolDataService.instance.documents;
    final map = <String, List<StudentDocumentDto>>{};
    for (final d in docs) {
      (map[_folderOf(t, d)] ??= []).add(d);
    }
    for (final list in map.values) {
      list.sort((a, b) => (a.title).toLowerCase().compareTo((b.title).toLowerCase()));
    }
    final entries = map.entries.toList()
      ..sort((a, b) {
        if (a.key == t.docsReportCards) return -1;
        if (b.key == t.docsReportCards) return 1;
        return a.key.toLowerCase().compareTo(b.key.toLowerCase());
      });
    return entries;
  }

  Future<void> _refresh() async {
    final t = AppLocalizations.of(context)!;
    final active = ActiveAccountService.instance.active;
    final accountId = active?.pluginAccountId;
    final base = active?.pluginBasePath;
    if (accountId != null && base != null && base.isNotEmpty) {
      try {
        await ApiClient.instance.dio
            .post<dynamic>('$base/accounts/$accountId/sync');
      } on DioException catch (e) {
        if (mounted) {
          showFToast(
            context: context,
            title: Text(t.docsSyncFailed('${e.response?.statusCode ?? t.docsNetwork}')),
          );
        }
      } catch (_) {/* fall through to the cache reload */}
    }
    await SchoolDataService.instance.refresh();
  }

  Future<void> _openDocument(StudentDocumentDto doc) async {
    final id = doc.id;
    if (id == null) return;
    final t = AppLocalizations.of(context)!;
    setState(() => _downloadingId = id);
    try {
      final bytes = await Backbone.current.downloadDocument(id);
      final dir = await getTemporaryDirectory();
      // The server-supplied name is untrusted - keep its last segment only.
      final base = p.basename(doc.fileName ?? '');
      final unusable = base.isEmpty || base == '.' || base == '..' || p.isAbsolute(base);
      final file = File(p.join(dir.path, unusable ? 'document-$id' : base));
      await file.writeAsBytes(bytes);
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done && mounted) {
        showFToast(
          context: context,
          title: Text(t.docsOpenFailed(result.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        showFToast(
          context: context,
          title: Text(t.docsOpenFailed(ApiError.describe(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final t = AppLocalizations.of(context)!;
    final folders = _folders(t);

    return FScaffold(
      header: FHeader.nested(
        title: Text(t.accountDocuments),
        prefixes: [FHeaderAction.back(onPress: () => Navigator.of(context).pop())],
      ),
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.viewPaddingOf(context).bottom),
          children: [
            if (folders.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 48),
                child: Center(
                  child: Text(t.docsEmpty,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.mutedForeground)),
                ),
              )
            else
              for (final folder in folders)
                _FolderTile(
                  name: folder.key,
                  files: folder.value,
                  downloadingId: _downloadingId,
                  onOpen: _openDocument,
                ),
          ],
        ),
      ),
    );
  }
}

class _FolderTile extends StatefulWidget {
  final String name;
  final List<StudentDocumentDto> files;
  final String? downloadingId;
  final Future<void> Function(StudentDocumentDto) onOpen;
  const _FolderTile({
    required this.name,
    required this.files,
    required this.downloadingId,
    required this.onOpen,
  });

  @override
  State<_FolderTile> createState() => _FolderTileState();
}

class _FolderTileState extends State<_FolderTile> {
  bool? _open;

  static String _fmtSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final t = AppLocalizations.of(context)!;
    // The report cards folder starts open.
    final open = _open ??= widget.name == t.docsReportCards;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FTile(
            prefix: Icon(open ? FIcons.folderOpen : FIcons.folder),
            title: Text(widget.name),
            details: Text('${widget.files.length}'),
            suffix: Icon(open ? FIcons.chevronDown : FIcons.chevronRight),
            onPress: () => setState(() => _open = !open),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final doc in widget.files)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: FTile(
                        prefix: widget.downloadingId == doc.id
                            ? const FCircularProgress()
                            : const Icon(FIcons.fileText),
                        title: Text(doc.title.isNotEmpty ? doc.title : (doc.fileName ?? t.docsFallbackTitle)),
                        subtitle: Text([
                          if (doc.enteredBy?.isNotEmpty ?? false) doc.enteredBy,
                          if (doc.fileSizeBytes != null) _fmtSize(doc.fileSizeBytes!),
                        ].whereType<String>().where((s) => s.isNotEmpty).join(' · ')),
                        suffix: Icon(FIcons.download, color: colors.mutedForeground),
                        onPress: widget.downloadingId == null ? () => widget.onOpen(doc) : null,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
