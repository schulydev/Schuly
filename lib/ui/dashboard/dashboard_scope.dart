import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:forui/assets.dart';

import '../../l10n/app_localizations.dart';
import '../../services/active_account_service.dart';
import '../core/ui/kit.dart';
import 'schools_sheet.dart';

/// What every tab needs from the dashboard: the Schuly account's name, email and picture, the private-mode title and
/// sign-out.
class DashboardScope extends InheritedWidget {
  const DashboardScope({super.key, required this.userName, required this.userEmail, required this.pictureUrl, required this.privateTitle, required this.onSignOut, required super.child});

  final String? userName;
  final String? userEmail;
  final String? pictureUrl;
  final String? privateTitle;
  final VoidCallback onSignOut;

  static DashboardScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<DashboardScope>();

  @override
  bool updateShouldNotify(DashboardScope old) =>
      userName != old.userName || userEmail != old.userEmail || pictureUrl != old.pictureUrl || privateTitle != old.privateTitle || onSignOut != old.onSignOut;
}

/// The school's short name at the top of every tab. Tapping it opens the Schools sheet.
class SchoolHeader extends StatelessWidget {
  const SchoolHeader({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ActiveAccountService.instance,
        builder: (context, _) {
          final name = ActiveAccountService.instance.active?.name;
          return BarButton(label: name?.isNotEmpty == true ? name! : AppLocalizations.of(context)!.appTitle, trailing: FLucideIcons.chevronsUpDown, onPress: () => openSchoolsSheet(context));
        },
      );
}
