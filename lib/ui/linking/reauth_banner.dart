import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../../l10n/app_localizations.dart';
import '../../services/linked_accounts_controller.dart';
import '../../services/reauth_request.dart';
import 'add_account_flow.dart';

/// Shown while a school login has expired: the last data stays on screen and this row opens the same link flow, re-signing
/// in the one account. Works the same in both modes, as the flow comes from the current backbone.
class ReauthBanner extends StatelessWidget {
  const ReauthBanner({required this.request, this.controller, super.key});

  final ReauthRequest request;
  final LinkedAccountsController? controller;

  Future<void> _open(BuildContext context) async {
    final c = controller ?? LinkedAccountsController.instance;
    if (c.provider(request.providerId) == null) await c.load();
    final provider = c.provider(request.providerId);
    if (provider == null || !context.mounted) return;
    await startProviderFlow(context, provider, reauthAccountId: request.accountId, controller: c);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FTile(
        title: Text(t.reauthBannerTitle),
        subtitle: Text(t.reauthBannerDetail(request.title)),
        suffix: FButton(style: FButtonStyle.primary(), mainAxisSize: MainAxisSize.min, onPress: () => _open(context), child: Text(t.accountsSignInAgain)),
        onPress: () => _open(context),
      ),
    );
  }
}
