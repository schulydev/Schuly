import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:forui/forui.dart';

import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../linking/provider_icon.dart';
import '../widgets/remote_icon.dart';
import '../core/ui/kit.dart';

const _kApple = 'apple';

/// The one place that decides the provider layout: on iOS, Apple is prominent and the rest sit behind a toggle.
bool _collapseOthers(List<SignInProvider> providers) =>
    defaultTargetPlatform == TargetPlatform.iOS &&
    providers.any((p) => p.key == _kApple);

/// The "Continue with ..." buttons for the single sign-on providers, shared by sign-in and create-account.
class ProviderButtons extends StatefulWidget {
  const ProviderButtons({super.key, required this.providers, required this.busy, required this.onSelect});

  final List<SignInProvider> providers;
  final bool busy;
  final ValueChanged<SignInProvider> onSelect;

  @override
  State<ProviderButtons> createState() => _ProviderButtonsState();
}

class _ProviderButtonsState extends State<ProviderButtons> {
  bool _expanded = false;

  Widget _button(AppLocalizations t, SignInProvider provider) {
    if (provider.key == _kApple) return AppleSignInButton(label: t.signInContinueWithApple, onPress: widget.busy ? null : () => widget.onSelect(provider));
    return FButton(
      style: blockButton(FButtonStyle.outline),
      onPress: widget.busy ? null : () => widget.onSelect(provider),
      // A bundled logo first: before sign-in there is no token to fetch one with.
      prefix: hasBundledLogo(provider.key)
          ? ProviderIcon(id: provider.key, size: 18)
          : (provider.iconUrl == null
                ? null
                : RemoteIcon(provider.iconUrl!, size: 18)),
      child: Text(t.signInContinueWith(provider.displayName)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final apple = widget.providers.where((p) => p.key == _kApple);
    final others = widget.providers.where((p) => p.key != _kApple).toList();
    final collapse = _collapseOthers(widget.providers) && others.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        for (final provider in apple) _button(t, provider),
        if (collapse)
          FButton(
            style: FButtonStyle.ghost(),
            onPress: () => setState(() => _expanded = !_expanded),
            suffix: Icon(_expanded ? FIcons.chevronUp : FIcons.chevronDown),
            child: Text(t.signInMoreOptions),
          ),
        if (!collapse || _expanded)
          for (final provider in others) _button(t, provider),
      ],
    );
  }
}

/// A Sign in with Apple button after Apple's guidelines: black with a white logo, white with a black one in dark mode.
class AppleSignInButton extends StatelessWidget {
  const AppleSignInButton({super.key, required this.label, required this.onPress});

  final String label;
  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) {
    final dark = context.theme.colors.brightness == Brightness.dark;
    final background = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    final foreground = dark ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
    return FButton(
      style: FButtonStyle.primary(
        (s) => s.copyWith(
          decoration: s.decoration.map((d) => d.copyWith(color: background)),
          contentStyle: (c) => c.copyWith(
            textStyle: c.textStyle.map((ts) => ts.copyWith(color: foreground)),
          ),
        ),
      ),
      onPress: onPress,
      prefix: SvgPicture.asset(
        'assets/providers/apple.svg',
        width: 18,
        height: 18,
        colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
      ),
      child: Text(label),
    );
  }
}
