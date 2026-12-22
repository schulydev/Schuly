import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:schuly_api/schuly_api.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../services/api_client.dart';
import '../../services/backbone/school_backbone.dart';
import '../../services/toast_service.dart';
import '../core/ui/kit.dart';
import '../core/ui/sheet.dart';
import '../core/ui/root_screen.dart';
import 'settings_card.dart';

const _handled = <String, dynamic>{ApiClient.handlesErrors: true};

/// Settings section for exporting or permanently deleting the account's
/// server-side data. In private mode nothing is ever stored server-side, so
/// this renders a single explanatory tile pointing at the sign-out
/// (disconnect) action instead.
class PrivacySettingsSection extends StatefulWidget {
  const PrivacySettingsSection({super.key});

  @override
  State<PrivacySettingsSection> createState() => _PrivacySettingsSectionState();
}

class _PrivacySettingsSectionState extends State<PrivacySettingsSection> {
  bool _exporting = false;

  static String _stamp(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final res = await ApiClient.instance.api.getAuthApi().apiAuthMeExportGet(extra: _handled);
      final data = res.data;
      if (data == null) throw StateError('Account export response had no body');
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/schuly-export-${_stamp(DateTime.now())}.json');
      await file.writeAsString(jsonEncode(standardSerializers.serializeWith(AccountExportDto.serializer, data)));
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
    } catch (e) {
      if (mounted) ToastService.error(AppLocalizations.of(context)!.exportDataFailed, e);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _delete() async {
    final password = await showSchulySheet<String>(context, builder: (_) => const _DeleteAccountSheet());
    if (password == null || !mounted) return;
    try {
      await ApiClient.instance.api.getAuthApi().apiAuthMeDelete(deleteAccountRequest: DeleteAccountRequest((b) => b.password = password.isEmpty ? null : password), extra: _handled);
      await signOutAndClear();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) ToastService.error(AppLocalizations.of(context)!.deleteAccountFailed, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;

    final backbone = Backbone.current;
    final canExport = backbone.can(BackboneCapability.dataExport);
    final canDelete = backbone.can(BackboneCapability.accountDeletion);
    if (!canExport && !canDelete) {
      return SettingsCard(
        title: t.privacySectionLabel,
        children: [FTile(title: Text(t.privacyPrivateModeTitle), subtitle: Text(t.privacyPrivateModeSubtitle))],
      );
    }
    return SettingsCard(
      title: t.settingsDangerZone,
      description: t.settingsDangerZoneDetail,
      danger: true,
      children: [
        if (canExport)
          FTile(
            title: Text(t.exportDataTitle),
            subtitle: Text(t.exportDataSubtitle),
            suffix: FButton(variant: .outline, mainAxisSize: MainAxisSize.min, onPress: _exporting ? null : _export, child: Text(_exporting ? t.exporting : t.exportAction)),
            onPress: _exporting ? null : _export,
          ),
        if (canDelete)
          FTile(
            title: Text(t.deleteAccountTitle),
            subtitle: Text(t.deleteAccountSubtitle),
            suffix: FButton(variant: .outline, style: dangerLabel(context), mainAxisSize: MainAxisSize.min, onPress: _delete, child: Text(t.delete)),
            onPress: _delete,
          ),
      ],
    );
  }
}

class _DeleteAccountSheet extends StatefulWidget {
  const _DeleteAccountSheet();

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  late final _ctrl = TextEditingController();
  late final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final confirmed = _ctrl.text.trim() == 'DELETE';

    return SchulySheet(
      title: t.deleteAccountDialogTitle,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text(t.deleteAccountDialogBody),
          FTextField(
            control: FTextFieldControl.managed(controller: _ctrl),
            label: Text(t.deleteAccountConfirmLabel),
            hint: 'DELETE',
            autocorrect: false,
          ),
          FTextField(
            control: FTextFieldControl.managed(controller: _password),
            label: Text(t.deleteAccountPasswordLabel),
            obscureText: true,
            autocorrect: false,
          ),
        ],
      ),
      footer: SheetButtons(
        left: FButton(variant: .outline, size: .lg, onPress: () => Navigator.of(context).pop(), child: Text(t.deleteAccountCancel)),
        right: FButton(variant: .destructive, size: .lg, onPress: confirmed ? () => Navigator.of(context).pop(_password.text) : null, child: Text(t.deleteAccountConfirm)),
      ),
    );
  }
}
