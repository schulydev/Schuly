import 'package:flutter_test/flutter_test.dart';
import 'package:schuly/services/linked_accounts_controller.dart';
import 'package:schuly/services/linking_service.dart';

import 'fakes/fake_linking_api.dart';

void main() {
  test('a provider is named by the provider list, whatever name the account came with', () async {
    final api = FakeLinkingApi()..store.add(const LinkedAccount(providerId: FakeLinkingApi.identity, providerName: 'identity', id: 'a1', title: 'Ada'));
    final controller = LinkedAccountsController(api: api);
    await controller.load();

    final account = controller.accounts.single;
    expect(controller.providerName(account), 'Identity');
    expect(controller.groupedByProvider().keys, ['Identity']);
  });

  test('a provider missing from the list keeps the name of the account', () async {
    final api = FakeLinkingApi()..store.add(const LinkedAccount(providerId: 'other', providerName: 'Other school', id: 'a1', title: 'Ada'));
    final controller = LinkedAccountsController(api: api);
    await controller.load();

    expect(controller.providerName(controller.accounts.single), 'Other school');
  });
}
