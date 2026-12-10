import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../services/totp_service.dart';
import '../../services/totp_vault.dart';
import 'totp_added_sheet.dart';
import 'totp_scan_screen.dart';
import '../../l10n/app_localizations.dart';
import '../core/ui/kit.dart';

class AddTotpScreen extends StatefulWidget {
  const AddTotpScreen({super.key});

  @override
  State<AddTotpScreen> createState() => _AddTotpScreenState();
}

class _AddTotpScreenState extends State<AddTotpScreen> {
  final _issuerCtrl = TextEditingController();
  final _accountCtrl = TextEditingController();
  final _secretCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _issuerCtrl.dispose();
    _accountCtrl.dispose();
    _secretCtrl.dispose();
    super.dispose();
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> _scan() async {
    final scanned = await Navigator.of(
      context,
    ).push<String>(SchulyRoute(builder: (_) => const TotpScanScreen()));
    if (scanned == null || scanned.isEmpty || !mounted) return;
    final entry = TotpEntry.fromPayload(_newId(), scanned);
    if (entry == null) {
      setState(
        () => _error = AppLocalizations.of(context)!.authInvalidQr,
      );
      return;
    }
    await _save(entry);
  }

  Future<void> _saveManual() async {
    final secret = _secretCtrl.text.trim();
    if (TotpConfig.tryParse(secret) == null) {
      setState(
        () => _error = AppLocalizations.of(context)!.authInvalidSecret,
      );
      return;
    }
    final entry = TotpEntry.fromPayload(
      _newId(),
      secret,
      issuer: _issuerCtrl.text.trim(),
      account: _accountCtrl.text.trim(),
    );
    if (entry == null) {
      setState(
        () => _error = AppLocalizations.of(context)!.authInvalidSecret,
      );
      return;
    }
    await _save(entry);
  }

  Future<void> _save(TotpEntry entry) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await TotpVault.instance.add(entry);
      if (!mounted) return;
      // Whoever issued the QR code usually wants a code back immediately, so
      // show it before this screen goes away.
      await showTotpAddedSheet(context, entry);
      if (mounted) Navigator.of(context).pop(entry);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final t = AppLocalizations.of(context)!;
    return FScaffold(
      header: FHeader.nested(
        title: Text(t.authAddTitle),
        prefixes: [
          FHeaderAction.back(onPress: () => Navigator.of(context).pop()),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: EdgeInsets.only(bottom: MediaQuery.viewPaddingOf(context).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  FButton(
                    onPress: _busy ? null : _scan,
                    prefix: const Icon(FIcons.scanQrCode),
                    child: Text(t.authScanQr),
                  ),
                  Row(
                    children: [
                      const Expanded(child: FDivider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          t.authOrManual,
                          style: typography.sm.copyWith(
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                      const Expanded(child: FDivider()),
                    ],
                  ),
                  FTextField(
                    control: FTextFieldControl.managed(controller: _issuerCtrl),
                    label: Text(t.authProviderLabel),
                    hint: t.authProviderHint,
                    autocorrect: false,
                  ),
                  FTextField(
                    control: FTextFieldControl.managed(
                      controller: _accountCtrl,
                    ),
                    label: Text(t.authAccountLabel),
                    hint: t.authAccountHint,
                    autocorrect: false,
                  ),
                  FTextField(
                    control: FTextFieldControl.managed(controller: _secretCtrl),
                    label: Text(t.authSetupKey),
                    hint: t.authSetupKeyHint,
                    autocorrect: false,
                  ),
                  FButton(
                    style: FButtonStyle.outline(),
                    onPress: _busy ? null : _saveManual,
                    child: Text(_busy ? t.saving : t.save),
                  ),
                  if (_error != null)
                    SelectableLabel(
                      _error!,
                      style: TextStyle(color: colors.destructive),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
