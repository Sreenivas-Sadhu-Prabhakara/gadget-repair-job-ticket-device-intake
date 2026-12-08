import 'dart:io';

import 'package:flutter/material.dart';

import '../data/book_store.dart';
import '../domain/book.dart';
import '../domain/dates.dart';
import '../domain/messages.dart';
import '../domain/money.dart';
import '../domain/ticket.dart';
import '../domain/workflow.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// One job ticket: the next step, the money, the messages, the signed intake
/// and the history.
class TicketScreen extends StatefulWidget {
  const TicketScreen({
    required this.ticketId,
    this.justOpened = false,
    super.key,
  });

  final String ticketId;

  /// Offer the intake receipt straight away after the customer signs.
  final bool justOpened;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  bool _showSecret = false;

  BookStore get _store => BookScope.read(context);

  Future<void> _step(
    Ticket Function(Ticket t, DateTime now) step, {
    String? done,
  }) async {
    final error = await _store.update(widget.ticketId, step);
    if (mounted) showOutcome(context, error, done: done);
  }

  Future<void> _estimate(Ticket t, Currency c) async {
    final r = await askAmount(
      context,
      title: t.estimate == null ? 'Give an estimate' : 'Revise the estimate',
      amountLabel: 'Total repair cost',
      textLabel: 'What you found',
      currency: c,
      initial: t.estimate,
      help: t.approvedAmount == null
          ? null
          : 'Approved so far: ${formatMoney(t.approvedAmount!, c)}. '
                'A higher figure needs the customer’s approval again.',
    );
    if (r == null) return;
    await _step((t, now) => giveEstimate(t, r.$1, r.$2, c, now));
  }

  Future<ApprovalChannel?> _channel(String title) =>
      showDialog<ApprovalChannel>(
        context: context,
        builder: (d) => SimpleDialog(
          title: Text(title),
          children: [
            for (final ch in ApprovalChannel.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(d, ch),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(ch.label, style: const TextStyle(fontSize: 17)),
                ),
              ),
          ],
        ),
      );

  Future<void> _ready(
    Ticket t,
    ShopSettings s, {
    required bool repaired,
  }) async {
    final c = s.currency;
    final r = await askAmount(
      context,
      title: repaired ? 'Repaired — final charge' : 'Return unrepaired',
      amountLabel: 'Total charge',
      currency: c,
      initial: repaired ? t.approvedAmount : t.intake.inspectionFee,
      help: repaired
          ? 'At most the approved ${formatMoney(t.approvedAmount ?? 0, c)}. '
                'Repair warranty: ${s.warrantyDays} days from pickup (change it in settings).'
          : 'At most the ${formatMoney(t.intake.inspectionFee, c)} inspection fee agreed at intake.',
    );
    if (r == null) return;
    await _step(
      (t, now) => markReady(
        t,
        repaired: repaired,
        charge: r.$1,
        warrantyDays: s.warrantyDays,
        currency: c,
        now: now,
      ),
    );
  }

  Future<void> _payment(Ticket t, Currency c) async {
    final r = await askAmount(
      context,
      title: 'Record a payment',
      amountLabel: 'Amount received',
      textLabel: 'Note (cash, UPI, GCash…)',
      currency: c,
      initial: t.finalCharge != null && t.balanceDue > 0 ? t.balanceDue : null,
    );
    if (r == null) return;
    await _step((t, now) => recordPayment(t, r.$1, r.$2, c, now));
  }

  Future<void> _parts() async {
    final note = await _askText('Parts ordered', 'Which part, from whom');
    if (note == null) return;
    await _step((t, now) => orderParts(t, note, now));
  }

  Future<void> _note() async {
    final note = await _askText('Add a note', 'Note');
    if (note == null) return;
    await _step((t, now) => addNote(t, note, now));
  }

  Future<String?> _askText(String title, String label) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _deliver(Ticket t, ShopSettings s) async {
    final signed = await Navigator.push<Strokes>(
      context,
      MaterialPageRoute(
        builder: (_) => _PickupScreen(ticket: t, settings: s),
      ),
    );
    if (signed == null) return;
    final c = s.currency;
    if (t.balanceDue > 0) {
      final err = await _store.update(
        t.id,
        (t, now) => recordPayment(t, t.balanceDue, 'Paid at pickup', c, now),
      );
      if (err != null) {
        if (mounted) showOutcome(context, err);
        return;
      }
    }
    await _step((t, now) => deliver(t, signed, c, now), done: 'Handed over');
  }

  Future<void> _message(
    String title,
    String text, {
    bool notice = false,
  }) async {
    final sent = await showMessageSheet(context, title: title, text: text);
    if (sent && notice) await _step(recordPickupNotice);
  }

  Future<void> _dispose(Ticket t, ShopSettings s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Close ${t.number} as unclaimed?'),
        content: Text(
          'The ticket closes, the passcode is erased and the device goes on the '
          'e-waste register to be handed to a recycler. Do this only under your '
          'written policy (${s.disposalAfterDays} days, '
          '${s.minNoticesBeforeDisposal} notices) and local law.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Close as unclaimed'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final err = await _store.disposeTicket(t.id);
    if (mounted) {
      showOutcome(context, err, done: 'Moved to the e-waste register');
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.justOpened) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final book = _store.book;
        final t = book.ticketById(widget.ticketId);
        if (t != null) {
          _message(
            'Intake receipt ${t.number}',
            intakeReceipt(book.settings, t),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final book = store.book;
    final t = book.ticketById(widget.ticketId);
    if (t == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Ticket not found')),
      );
    }
    final s = book.settings;
    final c = s.currency;
    final now = store.now();
    final text = Theme.of(context).textTheme;
    final i = t.intake;

    final actions = <Widget>[
      ..._nextSteps(t, s, now),
      if (t.status.isOpen) ...[
        OutlinedButton(
          onPressed: () => _payment(t, c),
          child: const Text('Record payment'),
        ),
        OutlinedButton(onPressed: _note, child: const Text('Add note')),
      ],
    ];

    return Scaffold(
      appBar: AppBar(title: Text(t.number)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${i.customerName} · ${i.customerPhone}',
                style: text.titleLarge,
              ),
              Text(i.deviceLine),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Chip(
                    label: Text(
                      t.status.label + (t.declined ? ' — declined' : ''),
                    ),
                  ),
                  if (book.isUnclaimed(t, now))
                    Chip(label: Text('Unclaimed ${daysWaiting(t, now)} days')),
                  if (t.warrantyEnds != null)
                    Chip(
                      label: Text(
                        dateOnly(now).isAfter(t.warrantyEnds!)
                            ? 'Warranty ended ${formatDate(t.warrantyEnds!)}'
                            : 'Under warranty to ${formatDate(t.warrantyEnds!)}',
                      ),
                    ),
                ],
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],

              _Section('Money'),
              _Row(
                'Inspection fee if not repaired',
                formatMoney(i.inspectionFee, c),
              ),
              if (t.estimate != null)
                _Row('Estimate', formatMoney(t.estimate!, c)),
              if (t.approvedAmount != null)
                _Row(
                  'Approved (${t.approvedVia?.label ?? ''})',
                  formatMoney(t.approvedAmount!, c),
                ),
              if (t.finalCharge != null)
                _Row('Final charge', formatMoney(t.finalCharge!, c)),
              _Row('Paid', formatMoney(t.paid, c)),
              if (t.status.isOpen)
                _Row('Balance', formatMoney(t.balanceDue, c), bold: true),

              _Section('Messages for the customer'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _message(
                      'Intake receipt ${t.number}',
                      intakeReceipt(s, t),
                    ),
                    child: const Text('Intake receipt'),
                  ),
                  if (t.status == TicketStatus.estimated)
                    OutlinedButton(
                      onPressed: () =>
                          _message('Estimate', estimateRequest(s, t)),
                      child: const Text('Estimate request'),
                    ),
                  if (t.status == TicketStatus.ready)
                    OutlinedButton(
                      onPressed: () => _message(
                        'Ready for pickup',
                        book.isUnclaimed(t, now)
                            ? unclaimedReminder(s, t, now)
                            : readyForPickup(s, t),
                        notice: true,
                      ),
                      child: Text(
                        book.isUnclaimed(t, now)
                            ? 'Unclaimed reminder'
                            : 'Ready-for-pickup message',
                      ),
                    ),
                  if (t.status == TicketStatus.delivered)
                    OutlinedButton(
                      onPressed: () =>
                          _message('Delivery receipt', deliveryReceipt(s, t)),
                      child: const Text('Delivery receipt'),
                    ),
                ],
              ),
              if (t.status == TicketStatus.ready)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Pickup notices sent: ${t.pickupNotices}'),
                ),

              _Section('Signed at intake — ${formatDateTime(t.receivedAt)}'),
              _Row('Fault reported', i.fault),
              _Row('Power', i.power.label),
              _Row(
                'Condition',
                i.condition.isEmpty
                    ? 'No visible damage noted'
                    : ConditionFlag.values
                          .where(i.condition.contains)
                          .map((f) => f.label)
                          .join(', '),
              ),
              if (i.conditionNotes.isNotEmpty) _Row('Notes', i.conditionNotes),
              _Row(
                'Accessories',
                i.accessories.isEmpty ? 'None' : i.accessories,
              ),
              if (i.colour.isNotEmpty) _Row('Colour', i.colour),
              _Row(
                'Data backup warning given',
                i.dataBackupAcknowledged ? 'Yes' : 'No',
              ),
              if (i.photoPaths.isNotEmpty)
                SizedBox(
                  height: 96,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in i.photoPaths)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, right: 8),
                          child: Image.file(
                            File(p),
                            height: 88,
                            errorBuilder: (_, _, _) => const SizedBox(
                              width: 88,
                              child: Center(child: Text('Photo missing')),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              _lockRow(t),
              const SizedBox(height: 8),
              SignatureView(strokes: t.intakeSignature.strokes),
              if (t.pickupSignature != null) ...[
                _Section(
                  'Signed at pickup — ${formatDateTime(t.pickupSignature!.signedAt)}',
                ),
                SignatureView(strokes: t.pickupSignature!.strokes),
              ],

              _Section('History'),
              for (final e in t.events.reversed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('${formatDateTime(e.at)} — ${e.text}'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _lockRow(Ticket t) {
    final lock = t.lock;
    if (!lock.holdsSecret) return _Row('Lock', lock.publicLabel);
    return Row(
      children: [
        Expanded(
          child: _Row(
            'Lock',
            _showSecret
                ? '${lock.kind.label}: ${lock.secret}'
                : '${lock.kind.label} (hidden)',
          ),
        ),
        TextButton(
          onPressed: () => setState(() => _showSecret = !_showSecret),
          child: Text(_showSecret ? 'Hide' : 'Show'),
        ),
        TextButton(
          onPressed: () => _step(eraseSecret, done: 'Passcode erased'),
          child: const Text('Erase'),
        ),
      ],
    );
  }

  List<Widget> _nextSteps(Ticket t, ShopSettings s, DateTime now) {
    final c = s.currency;
    Widget main(String label, VoidCallback f) =>
        FilledButton(onPressed: f, child: Text(label));
    Widget other(String label, VoidCallback f) =>
        OutlinedButton(onPressed: f, child: Text(label));
    final revise = other(
      t.estimate == null ? 'Give estimate' : 'Revise estimate',
      () => _estimate(t, c),
    );
    final returnIt = other(
      'Return unrepaired',
      () => _ready(t, s, repaired: false),
    );
    switch (t.status) {
      case TicketStatus.received:
        return [main('Give estimate', () => _estimate(t, c)), returnIt];
      case TicketStatus.estimated:
        return [
          main('Customer approved', () async {
            final via = await _channel('How did the customer approve?');
            if (via != null) await _step((t, now) => approve(t, via, c, now));
          }),
          if (!t.declined)
            other('Customer declined', () async {
              final via = await _channel('How did the customer decline?');
              if (via != null) await _step((t, now) => decline(t, via, now));
            }),
          revise,
          returnIt,
        ];
      case TicketStatus.approved:
        return [
          main('Start repair', () => _step(startRepair)),
          other('Parts ordered', _parts),
          other('Repaired — ready', () => _ready(t, s, repaired: true)),
          revise,
          returnIt,
        ];
      case TicketStatus.awaitingParts:
        return [
          main('Parts arrived', () => _step(startRepair)),
          other('Repaired — ready', () => _ready(t, s, repaired: true)),
          revise,
          returnIt,
        ];
      case TicketStatus.inRepair:
        return [
          main('Repaired — ready', () => _ready(t, s, repaired: true)),
          other('Parts ordered', _parts),
          revise,
          returnIt,
        ];
      case TicketStatus.ready:
        final waited = daysWaiting(t, now);
        return [
          main('Hand over', () => _deliver(t, s)),
          if (waited >= s.disposalAfterDays)
            other('Close as unclaimed', () => _dispose(t, s)),
        ];
      case TicketStatus.delivered:
      case TicketStatus.disposed:
        return const [];
    }
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$label: '),
          TextSpan(
            text: value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The customer checks the device against the intake record and signs for
/// it. Pops with the signature strokes, or nothing if cancelled.
class _PickupScreen extends StatefulWidget {
  const _PickupScreen({required this.ticket, required this.settings});

  final Ticket ticket;
  final ShopSettings settings;

  @override
  State<_PickupScreen> createState() => _PickupScreenState();
}

class _PickupScreenState extends State<_PickupScreen> {
  Strokes _strokes = const [];

  @override
  Widget build(BuildContext context) {
    final t = widget.ticket;
    final s = widget.settings;
    final due = t.balanceDue;
    final blank = Signature.isBlank(_strokes);
    return Scaffold(
      appBar: AppBar(title: Text('Hand over ${t.number}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(t.intake.deviceLine),
            const SizedBox(height: 8),
            Text(
              'Condition at intake: ${t.intake.condition.isEmpty ? 'no visible damage noted' : ConditionFlag.values.where(t.intake.condition.contains).map((f) => f.label).join(', ')}.',
            ),
            Text(
              'Accessories to return: ${t.intake.accessories.isEmpty ? 'none' : t.intake.accessories}.',
            ),
            const SizedBox(height: 12),
            Text(
              due > 0
                  ? 'Collect ${formatMoney(due, s.currency)} now. It is recorded as paid when the customer signs.'
                  : due < 0
                  ? 'Refund ${formatMoney(-due, s.currency)} of the advance.'
                  : 'Nothing is owed.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (t.repaired == true && t.warrantyDays > 0)
              Text(
                'Repair warranty: ${t.warrantyDays} days from today. ${s.warrantyTerms}',
              ),
            const SizedBox(height: 16),
            const Text(
              'Customer signs: received the device and accessories as listed.',
            ),
            const SizedBox(height: 8),
            SignaturePad(onChanged: (v) => setState(() => _strokes = v)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: blank ? null : () => Navigator.pop(context, _strokes),
              child: const Text('Confirm hand-over'),
            ),
          ],
        ),
      ),
    );
  }
}
