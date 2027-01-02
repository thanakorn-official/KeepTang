import 'package:flutter/material.dart';

import 'safe_sheet.dart';

import '../models/payment_account.dart';
import '../onboarding/onboarding_widgets.dart';
import '../services/guest_service.dart';
import '../services/payment_account_store.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';
import 'balance_input_box.dart';
import 'disc.dart';
import '../utils/app_tokens.dart';
import '../utils/readable.dart';

/// An account the slips point at that the app does not have yet.
class NewAccountDraft {
  NewAccountDraft({
    required this.bankName,
    required this.type,
    required this.suggestedName,
    this.accountSuffix,
    this.slipCount = 0,
    this.outSatang = 0,
    this.inSatang = 0,
  });

  final String bankName;
  final PaymentAccountType type;
  final String? accountSuffix;
  final String suggestedName;

  /// How many of the chosen slips use it, and their totals each way.
  final int slipCount;
  final int outSatang;
  final int inSatang;
}

/// Every new account found in the chosen slips, on one sheet: a strip of
/// accounts at the top (tap to jump), one swipeable page per account with a
/// live preview card, its name and its balance now, and a single button
/// that adds them all. Returns the accounts in [drafts] order, or null if
/// the user backs out (then nothing is saved).
Future<List<PaymentAccount>?> showNewAccountsSheet(
  BuildContext context, {
  required List<NewAccountDraft> drafts,
  required List<PaymentAccount> existing,
}) {
  // Safe sheet: its buttons stay above the system navigation bar.
  return showSafeSheet<List<PaymentAccount>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: false,
    enableDrag: false,
    showDragHandle: true,
    builder: (_) => NewAccountsSheet(drafts: drafts, existing: existing),
  );
}

class NewAccountsSheet extends StatefulWidget {
  const NewAccountsSheet(
      {super.key, required this.drafts, required this.existing});

  final List<NewAccountDraft> drafts;
  final List<PaymentAccount> existing;

  @override
  State<NewAccountsSheet> createState() => _NewAccountsSheetState();
}

class _NewAccountsSheetState extends State<NewAccountsSheet> {
  final _pages = PageController();
  late final List<TextEditingController> _names = [
    for (final d in widget.drafts) TextEditingController(text: d.suggestedName)
  ];
  late final List<TextEditingController> _balances = [
    for (final _ in widget.drafts) TextEditingController()
  ];
  late final List<String?> _nameErrors =
      List.filled(widget.drafts.length, null);
  late final List<String?> _balanceErrors =
      List.filled(widget.drafts.length, null);
  var _page = 0;
  var _tried = false;

  int get _count => widget.drafts.length;

  @override
  void dispose() {
    _pages.dispose();
    for (final c in [..._names, ..._balances]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Checks page [i]; with [show] its errors appear under the fields.
  bool _valid(int i, {bool show = false}) {
    final name = _names[i].text.trim();
    String? nameError;
    final lower = name.toLowerCase();
    final clash = widget.existing.any((a) => a.name.toLowerCase() == lower) ||
        [
          for (var j = 0; j < _count; j++)
            if (j != i) _names[j].text.trim().toLowerCase()
        ].contains(lower);
    if (name.isEmpty || name == PaymentAccountStore.reservedName || clash) {
      nameError = T.get('obPaymentNameDuplicate');
    }
    final balanceError = Money.parse(_balances[i].text) == null
        ? T.get('obBalanceInvalid')
        : null;
    if (show) {
      _nameErrors[i] = nameError;
      _balanceErrors[i] = balanceError;
    }
    return nameError == null && balanceError == null;
  }

  void _go(int i) => _pages.animateToPage(i,
      duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);

  void _submit() {
    setState(() {
      _tried = true;
      for (var i = 0; i < _count; i++) {
        _valid(i, show: true);
      }
    });
    final firstBad = [for (var i = 0; i < _count; i++) i]
        .where((i) => !_valid(i))
        .firstOrNull;
    if (firstBad != null) {
      _go(firstBad);
      return;
    }
    final now = DateTime.now();
    Navigator.pop(context, [
      for (var i = 0; i < _count; i++)
        PaymentAccount(
          id: PaymentAccountStore.newId('acc'),
          ownerScope: GuestService.workspaceScope,
          type: widget.drafts[i].type,
          name: _names[i].text.trim(),
          bankName: widget.drafts[i].bankName,
          accountSuffix: widget.drafts[i].accountSuffix,
          referenceBalanceSatang: Money.parse(_balances[i].text)!,
          referenceAt: now,
          createdFromSlip: true,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final last = _page == _count - 1;
    final tight = _tight(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.add_card_rounded,
                        color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(T.count('newAccTitle', _count),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                ]),
                // On a small screen or with large text it scrolls with the
                // page instead, or the fields below are left no room.
                if (!tight) ...[
                  const SizedBox(height: 8),
                  _about(scheme),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_count > 1) _strip(scheme),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 520),
              child: PageView.builder(
                controller: _pages,
                itemCount: _count,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, i) => _pageFor(i, scheme),
              ),
            ),
          ),
          if (_count > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _count; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _page ? 20 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == _page
                              ? scheme.primary
                              : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                  ],
                ),
                if (!tight) ...[
                  const SizedBox(height: 4),
                  Text(T.get('newAccSwipe'),
                      style: TextStyle(
                          fontSize: 13.5, color: scheme.onSurfaceVariant)),
                ],
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Row(children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(T.get('obCancel')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: !last && !_tried
                      ? OutlinedButton.icon(
                          onPressed: () => _go(_page + 1),
                          icon:
                              const Icon(Icons.arrow_forward_rounded, size: 18),
                          label: Text(T.get('newAccNext'),
                              overflow: TextOverflow.ellipsis),
                        )
                      : FilledButton.icon(
                          onPressed: _submit,
                          icon: const Icon(Icons.check_rounded),
                          label: Text(T.count('newAccAddN', _count),
                              overflow: TextOverflow.ellipsis),
                        ),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  /// One pill per account: brand colour, name, and a mark once it is
  /// filled in (or a warning after a failed try).
  Widget _strip(ColorScheme scheme) => SizedBox(
        height: 44,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          scrollDirection: Axis.horizontal,
          itemCount: _count,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final d = widget.drafts[i];
            final tint = accountColor(d.type, d.bankName);
            final on = i == _page;
            final ok = _valid(i);
            final bad = _tried && !ok;
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _go(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: on
                      ? scheme.inverseSurface
                      : Theme.of(context).inputDecorationTheme.fillColor,
                  borderRadius: AppRadius.circularMd,
                  border: Border.all(
                      color: bad ? scheme.error : Colors.transparent,
                      width: 1.6),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    bad
                        ? Icons.error_rounded
                        : ok
                            ? Icons.check_circle_rounded
                            : (d.type == PaymentAccountType.eWallet
                                ? Icons.account_balance_wallet_rounded
                                : Icons.account_balance_rounded),
                    size: 18,
                    color: on ? Colors.white : (bad ? scheme.error : tint),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _names[i].text.trim().isEmpty
                        ? d.bankName
                        : _names[i].text.trim(),
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : scheme.onSurface),
                  ),
                ]),
              ),
            );
          },
        ),
      );

  static bool _tight(BuildContext context) =>
      Readable.largeText(context) || MediaQuery.sizeOf(context).height < 640;

  Widget _about(ColorScheme scheme) => Text(T.get('newAccDesc'),
      style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35));

  Widget _pageFor(int i, ColorScheme scheme) {
    final d = widget.drafts[i];
    final tint = accountColor(d.type, d.bankName);
    final balance = Money.parse(_balances[i].text);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_tight(context)) ...[
            _about(scheme),
            const SizedBox(height: 12),
          ],
          if (_count > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                T
                    .get('newAccStep')
                    .replaceAll('{i}', '${i + 1}')
                    .replaceAll('{n}', '$_count'),
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant),
              ),
            ),
          AccountCard(
            type: d.type,
            bank: d.bankName,
            name: _names[i].text.trim().isEmpty
                ? d.bankName
                : _names[i].text.trim(),
            balanceText: balance == null
                ? '฿—'
                : Money.format(balance, withSymbol: true),
          ),
          const SizedBox(height: 12),
          _usage(d, scheme),
          const SizedBox(height: 16),
          TextField(
            controller: _names[i],
            maxLength: 30,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {
              if (_tried) _valid(i, show: true);
            }),
            decoration:
                obDecoration(T.get('obAccountName'), error: _nameErrors[i]),
          ),
          const SizedBox(height: 4),
          Text(T.get('obBalanceLabel'),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          BalanceInputBox(
            controller: _balances[i],
            tint: tint,
            error: _balanceErrors[i],
            onChanged: () => setState(() {
              if (_tried) _valid(i, show: true);
            }),
            onSubmitted: () => i < _count - 1 ? _go(i + 1) : _submit(),
          ),
          const SizedBox(height: 6),
          Text(T.get('obBalanceHelp'),
              style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  /// "From 3 slips · paid out ฿1,200 · received ฿300".
  Widget _usage(NewAccountDraft d, ColorScheme scheme) {
    Widget pill(IconData icon, String text, Color color) =>
        Tag(text, icon: icon, color: color);
    return Wrap(spacing: 8, runSpacing: 8, children: [
      pill(Icons.receipt_long_rounded, T.count('newAccUsedBy', d.slipCount),
          scheme.primary),
      if (d.outSatang > 0)
        pill(
            Icons.north_east_rounded,
            '${T.get('newAccOut')} ${Money.format(d.outSatang, withSymbol: true)}',
            Colors.red.shade700),
      if (d.inSatang > 0)
        pill(
            Icons.south_west_rounded,
            '${T.get('newAccIn')} ${Money.format(d.inSatang, withSymbol: true)}',
            const Color(0xFF1FA463)),
    ]);
  }
}
