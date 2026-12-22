import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:forui/forui.dart';
import 'package:forui/assets.dart';

import '../../config/backend_config.dart';
import '../widgets/remote_icon.dart';

/// Real logos bundled with the app, by provider or school system id. Bundled, so they also show before sign-in.
const _bundled = <String, String>{
  'schulnetz': 'assets/schoolsystems/schulnetz.webp',
  'odaorg': 'assets/schoolsystems/odaorg.webp',
  'microsoft': 'assets/providers/microsoft.svg',
};

/// The Lucide icons a provider may name, as the web's `provider-icons.ts` registers them; anything else is a link.
IconData lucideIcon(String? name) => switch (name) {
      'backpack' => FLucideIcons.backpack,
      'book-open' => FLucideIcons.bookOpen,
      'briefcase' => FLucideIcons.briefcase,
      'building' => FLucideIcons.building,
      'building-2' => FLucideIcons.building2,
      'calendar' => FLucideIcons.calendar,
      'calendar-days' => FLucideIcons.calendarDays,
      'chart-column' => FLucideIcons.chartColumn,
      'cloud' => FLucideIcons.cloud,
      'file-text' => FLucideIcons.fileText,
      'folder' => FLucideIcons.folder,
      'globe' => FLucideIcons.globe,
      'graduation-cap' => FLucideIcons.graduationCap,
      'hard-drive' => FLucideIcons.hardDrive,
      'key-round' => FLucideIcons.keyRound,
      'layout-grid' => FLucideIcons.layoutGrid,
      'library' => FLucideIcons.library,
      'mail' => FLucideIcons.mail,
      'message-square' => FLucideIcons.messageSquare,
      'messages-square' => FLucideIcons.messagesSquare,
      'notebook' => FLucideIcons.notebook,
      'notebook-pen' => FLucideIcons.notebookPen,
      'school' => FLucideIcons.school,
      'shield-check' => FLucideIcons.shieldCheck,
      'user-x' => FLucideIcons.userX,
      'users' => FLucideIcons.users,
      _ => FLucideIcons.link,
    };

/// A provider's logo: the bundled real logo when the app has one, else the sanitized SVG the server hosts (fetched
/// with the account's token), else its Lucide icon.
class ProviderIcon extends StatelessWidget {
  const ProviderIcon({super.key, required this.id, this.lucide, this.svgUrl, this.size = 20});

  final String id;
  final String? lucide;
  final String? svgUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(lucideIcon(lucide), size: size);
    final asset = _bundled[id];
    if (asset != null) {
      return asset.endsWith('.svg')
          ? SvgPicture.asset(asset, width: size, height: size)
          : Image.asset(asset, width: size, height: size, fit: BoxFit.contain, errorBuilder: (_, _, _) => fallback);
    }
    final url = BackendConfig.resolveUrl(svgUrl);
    if (url != null) return RemoteIcon(url, size: size);
    return fallback;
  }
}

/// True when the app bundles a logo for [id].
bool hasBundledLogo(String id) => _bundled.containsKey(id);
