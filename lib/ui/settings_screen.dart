import 'package:flutter/material.dart';

import '../domain/book.dart';
import '../domain/export.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// Shop details, the shop's own policy numbers, exports and deletion.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final ShopSettings _s = BookScope.read(context).book.settings;
  late final _name = TextEditingController(text: _s.shopName);
  late final _phone = TextEditingController(text: _s.shopPhone);
  late final _warranty = TextEditingController(text: '${_s.warrantyDays}');
  late final _unclaimed = TextEditingController(
    text: '${_s.unclaimedAfterDays}',
  );
  late final _disposal = TextEditingController(text: '${_s.disposalAfterDays}');
  late final _notices = TextEditingController(
    text: '${_s.minNoticesBeforeDisposal}',
  );
  late final _warrantyTerms = TextEditingController(text: _s.warrantyTerms);
  late final _intakeTerms = TextEditingController(text: _s.intakeTerms);
  late Currency _currency = _s.currency;

  Future<void> _save() async {
    int n(TextEditingController c) => int.tryParse(c.text.trim()) ?? -1;
    final err = await BookScope.read(context).saveSettings(
      _s.copyWith(
        shopName: _name.text.trim(),
        shopPhone: _phone.text.trim(),
        currency: _currency,
        warrantyDays: n(_warranty),
        unclaimedAfterDays: n(_unclaimed),
        disposalAfterDays: n(_disposal),
        minNoticesBeforeDisposal: n(_notices),
        warrantyTerms: _warrantyTerms.text.trim(),
        intakeTerms: _intakeTerms.text.trim(),
      ),
    );
    if (mounted) showOutcome(context, err, done: 'Saved');
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete every ticket?'),
        content: const Text(
          'Every ticket, photo, passcode and e-waste line on this phone is '
          'deleted. There is no copy anywhere else. Export first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await BookScope.photosOf(context)?.deleteAll();
    if (!mounted) return;
    await BookScope.read(context).deleteEverything();
    if (mounted) Navigator.pop(context);
  }

  Widget _f(
    TextEditingController c,
    String label, {
    bool number = false,
    int lines = 1,
    String? help,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      maxLines: lines,
      keyboardType: number ? TextInputType.number : null,
      decoration: InputDecoration(
        labelText: label,
        helperText: help,
        helperMaxLines: 3,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Shop settings')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Everything is kept on this phone only. There is no cloud backup and no sync — export regularly.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 16),
              _f(_name, 'Shop name'),
              _f(_phone, 'Shop phone (printed on receipts)'),
              SegmentedButton<Currency>(
                segments: [
                  for (final c in Currency.values)
                    ButtonSegment(
                      value: c,
                      label: Text('${c.symbol} ${c.code}'),
                    ),
                ],
                selected: {_currency},
                onSelectionChanged: (v) => setState(() => _currency = v.first),
              ),
              const SizedBox(height: 16),
              Text('Your shop policy', style: text.titleMedium),
              const SizedBox(height: 8),
              _f(
                _warranty,
                'Repair warranty (days from pickup)',
                number: true,
                help:
                    'Your own warranty on the repair. Applies to devices marked ready from now on.',
              ),
              _f(
                _unclaimed,
                'Show as unclaimed after (days ready)',
                number: true,
              ),
              _f(
                _disposal,
                'Disposal allowed after (days ready)',
                number: true,
                help:
                    'Your written policy. Check local law on abandoned goods before disposing of anything.',
              ),
              _f(
                _notices,
                'Pickup notices required before disposal',
                number: true,
              ),
              _f(
                _warrantyTerms,
                'Warranty terms (sent with the pickup message)',
                lines: 3,
              ),
              _f(
                _intakeTerms,
                'Intake terms (printed on the receipt)',
                lines: 3,
              ),
              FilledButton(
                onPressed: _save,
                child: const Text('Save settings'),
              ),
              const SizedBox(height: 24),
              Text('Export', style: text.titleMedium),
              const SizedBox(height: 8),
              Text(
                statusSummary(book).isEmpty
                    ? 'No tickets yet.'
                    : statusSummary(book),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => showMessageSheet(
                  context,
                  title: 'Job register (CSV)',
                  text: ticketsCsv(book),
                ),
                child: const Text('Export every ticket (CSV)'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => showMessageSheet(
                  context,
                  title: 'E-waste register (CSV)',
                  text: ewasteCsv(book),
                ),
                child: const Text('Export e-waste register (CSV)'),
              ),
              const SizedBox(height: 24),
              Text('What this app does not do', style: text.titleMedium),
              const SizedBox(height: 8),
              const Text(
                'No account, no cloud, no sync, no network calls: the book is on this phone only. '
                'It never sends a message itself — it hands text to your own WhatsApp or SMS. '
                'It does not check an IMEI against any blacklist or stolen-phone register, '
                'does not verify a recycler’s registration, and does not decide what local law '
                'allows you to do with an abandoned device.',
              ),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: _deleteAll,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Delete all data on this phone'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
