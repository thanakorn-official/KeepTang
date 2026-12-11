import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/payment_account.dart';
import 'package:keeptang/services/slips/slip_import_planner.dart';

void main() {
  const gsb = NewAccountProposal(
      bankName: 'GSB', type: PaymentAccountType.bank, accountSuffix: '3316');
  const kbank = NewAccountProposal(
      bankName: 'KBank', type: PaymentAccountType.bank, accountSuffix: '6087');
  const kbank2 = NewAccountProposal(
      bankName: 'KBank', type: PaymentAccountType.bank, accountSuffix: '1234');

  test("each slip's new account is offered once, in the order found", () {
    final found = collectProposals([gsb, null, kbank, gsb, kbank]);
    expect(found.keys, ['GSB|3316', 'KBank|6087']);
  });

  test('a slip into another account can pick it before it is created', () {
    // The GSB slip only proposed GSB; KBank came from another slip.
    final found = collectProposals([gsb, null, kbank]);
    expect(found.values, contains(kbank));
  });

  test('two accounts at one bank are told apart by number', () {
    final all = collectProposals([gsb, kbank, kbank2]).values;
    expect(proposalLabel(gsb, all), 'GSB');
    expect(proposalLabel(kbank, all), 'KBank ··6087');
    expect(proposalLabel(kbank2, all), 'KBank ··1234');
  });
}
