import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every Dart file under lib/ that is hand written (the generated API client and localizations are left out).
Iterable<File> _sources() sync* {
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll('\\', '/');
    if (path.startsWith('lib/api/') || path.startsWith('lib/l10n/')) continue;
    yield entity;
  }
}

String _path(File f) => f.path.replaceAll('\\', '/');

void main() {
  group('app mode', () {
    // The mode is a gate decision. Everything else asks the backbone for a capability.
    const gate = {'lib/main.dart', 'lib/ui/core/ui/root_screen.dart'};

    test('only the backbone and the app gate import app_mode_service.dart', () {
      final offenders = <String>[];
      for (final file in _sources()) {
        final path = _path(file);
        if (path.startsWith('lib/services/backbone/') || gate.contains(path)) {
          continue;
        }
        if (RegExp(
          r'''import\s+['"][^'"]*app_mode_service\.dart['"]''',
        ).hasMatch(file.readAsStringSync())) {
          offenders.add(path);
        }
      }
      expect(
        offenders,
        isEmpty,
        reason:
            'Ask Backbone.current.can(BackboneCapability.x) instead of checking the app mode.',
      );
    });

    test('the gate list names files that exist', () {
      for (final path in gate) {
        expect(File(path).existsSync(), isTrue, reason: path);
      }
    });
  });

  group('forui only', () {
    // Files that still import Material. This list may only shrink: a new UI file uses Forui and widgets.dart.
    const materialImports = {
      'lib/main.dart',
      'lib/services/theme_service.dart',
      'lib/ui/account/account_page.dart',
      'lib/ui/account/student_id_page.dart',
      'lib/ui/auth/sign_in_screen.dart',
      'lib/ui/authenticator/add_totp_screen.dart',
      'lib/ui/authenticator/authenticator_vault_screen.dart',
      'lib/ui/authenticator/totp_added_sheet.dart',
      'lib/ui/authenticator/totp_field_picker.dart',
      'lib/ui/authenticator/totp_scan_screen.dart',
      'lib/ui/core/theme/schuly_theme.dart',
      'lib/ui/core/ui/kit.dart',
      'lib/ui/core/ui/root_screen.dart',
      'lib/ui/dashboard/dashboard_screen.dart',
      'lib/ui/dashboard/schools_sheet.dart',
      'lib/ui/documents/documents_page.dart',
      'lib/ui/linking/link_flow_screen.dart',
      'lib/ui/linking/link_step_view.dart',
      'lib/ui/onboarding/onboarding_screen.dart',
      'lib/ui/settings/settings_screen.dart',
      'lib/ui/update/required_update_screen.dart',
      'lib/ui/widgets/suggestion_picker.dart',
    };

    final materialImport = RegExp(
      r'''import\s+['"]package:flutter/material\.dart['"]''',
    );

    test('no new file imports Material', () {
      final offenders = [
        for (final file in _sources())
          if (!materialImports.contains(_path(file)) &&
              materialImport.hasMatch(file.readAsStringSync()))
            _path(file),
      ];
      expect(
        offenders,
        isEmpty,
        reason:
            'Build with Forui widgets; import package:flutter/widgets.dart for the basics.',
      );
    });

    test('the allowed list has no stale entries', () {
      final stale = [
        for (final path in materialImports)
          if (!File(path).existsSync() ||
              !materialImport.hasMatch(File(path).readAsStringSync()))
            path,
      ];
      expect(
        stale,
        isEmpty,
        reason: 'Remove files that no longer import Material from the list.',
      );
    });

    // Material widgets that Forui replaces. The onboarding card still draws on Material and InkWell.
    const materialWidgetFiles = {
      'lib/ui/onboarding/onboarding_screen.dart',
      'lib/ui/authenticator/authenticator_vault_screen.dart',
    };
    final materialWidget = RegExp(
      r'\b(Scaffold|ElevatedButton|TextButton|OutlinedButton|IconButton|FloatingActionButton|AlertDialog|SnackBar|ListTile|TextField|TextFormField|CircularProgressIndicator|LinearProgressIndicator|AppBar|InkWell|Material)\(',
    );

    test('no new file builds a Material widget', () {
      final offenders = [
        for (final file in _sources())
          if (!materialWidgetFiles.contains(_path(file)) &&
              materialWidget.hasMatch(file.readAsStringSync()))
            _path(file),
      ];
      expect(offenders, isEmpty);
    });
  });
}
