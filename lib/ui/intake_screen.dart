import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/imei.dart';
import '../domain/lock.dart';
import '../domain/money.dart';
import '../domain/ticket.dart';
import '../domain/workflow.dart';
import 'app_scope.dart';
import 'ticket_screen.dart';
import 'widgets.dart';

/// The counter form. Nothing becomes a ticket until every check passes and the
/// customer has signed — and once signed, the intake cannot be edited.
class IntakeScreen extends StatefulWidget {
  const IntakeScreen({super.key});

  @override
  State<IntakeScreen> createState() => _IntakeScreenState();
}

class _IntakeScreenState extends State<IntakeScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _model = TextEditingController();
  final _imei = TextEditingController();
  final _serial = TextEditingController();
  final _colour = TextEditingController();
  final _fault = TextEditingController();
  final _notes = TextEditingController();
  final _accessories = TextEditingController();
  final _secret = TextEditingController();
  final _estimate = TextEditingController();
  final _fee = TextEditingController();
  final _advance = TextEditingController();

  DeviceKind _kind = DeviceKind.phone;
  PowerState _power = PowerState.powersOn;
  final Set<ConditionFlag> _condition = {};
  LockKind _lock = LockKind.none;
  String _pattern = '';
  bool _backupAck = false;
  Strokes _signature = const [];
  final List<String> _photos = [];
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [
      _name, _phone, _model, _imei, _serial, _colour, _fault, _notes, //
      _accessories, _secret, _estimate, _fee, _advance,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Empty boxes count as zero; anything else must parse.
  int? _optionalAmount(TextEditingController c) =>
      c.text.trim().isEmpty ? 0 : parseAmount(c.text);

  IntakeForm _form() => IntakeForm(
    intake: Intake(
      customerName: _name.text,
      customerPhone: _phone.text,
      kind: _kind,
      brandModel: _model.text,
      imei: _kind.hasImei ? _imei.text : '',
      serial: _serial.text,
      colour: _colour.text,
      fault: _fault.text,
      condition: Set.of(_condition),
      power: _power,
      conditionNotes: _notes.text,
      accessories: _accessories.text,
      photoPaths: List.of(_photos),
      inspectionFee: _optionalAmount(_fee) ?? -1,
      dataBackupAcknowledged: _backupAck,
    ),
    lockKind: _lock,
    lockSecret: _lock == LockKind.pattern ? _pattern : _secret.text,
    signatureStrokes: _signature,
  );

  List<String> _problems() {
    final out = _form().problems();
    if (_optionalAmount(_estimate) == null) out.add('Check the estimate');
    if (_optionalAmount(_advance) == null) out.add('Check the advance');
    return out;
  }

  Future<void> _takePhoto() async {
    final photos = BookScope.photosOf(context);
    final path = await photos?.take();
    if (path != null) setState(() => _photos.add(path));
  }

  Future<void> _save() async {
    if (_saving || _problems().isNotEmpty) return;
    setState(() => _saving = true);
    final store = BookScope.read(context);
    final c = store.book.currency;
    try {
      final ticket = await store.openTicket(_form());
      final estimate = _optionalAmount(_estimate) ?? 0;
      final advance = _optionalAmount(_advance) ?? 0;
      if (estimate > 0) {
        await store.update(
          ticket.id,
          (t, now) => giveEstimate(t, estimate, '', c, now),
        );
      }
      if (advance > 0) {
        await store.update(
          ticket.id,
          (t, now) => recordPayment(t, advance, 'Advance at intake', c, now),
        );
      }
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => TicketScreen(ticketId: ticket.id, justOpened: true),
        ),
      );
    } on WorkflowError catch (e) {
      if (mounted) showOutcome(context, e.message);
      setState(() => _saving = false);
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    TextInputType? keyboard,
    int lines = 1,
    String? error,
    String? help,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: c,
      keyboardType: keyboard,
      maxLines: lines,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        errorText: error,
        helperText: help,
      ),
    ),
  );

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  @override
  Widget build(BuildContext context) {
    final currency = BookScope.of(context).book.currency;
    final problems = _problems();
    final imeiStatus = checkImei(_imei.text);
    final camera = BookScope.photosOf(context) != null;

    return Scaffold(
      appBar: AppBar(title: const Text('New intake')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading('Customer'),
              _field(_name, 'Name'),
              _field(
                _phone,
                'Phone (for the pickup message)',
                keyboard: TextInputType.phone,
              ),

              _heading('Device'),
              SegmentedButton<DeviceKind>(
                segments: [
                  for (final k in DeviceKind.values)
                    ButtonSegment(value: k, label: Text(k.label)),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 12),
              _field(_model, 'Brand and model'),
              if (_kind.hasImei)
                _field(
                  _imei,
                  'IMEI',
                  keyboard: TextInputType.number,
                  error: imeiProblem(imeiStatus),
                  help: imeiStatus == ImeiStatus.valid
                      ? 'Check digit OK'
                      : 'Dial *#06# or read the tray / box',
                ),
              _field(
                _serial,
                _kind.hasImei ? 'Serial number (if no IMEI)' : 'Serial number',
              ),
              _field(_colour, 'Colour'),
              _field(_fault, 'Fault as the customer describes it', lines: 2),

              _heading('Condition at the counter'),
              Wrap(
                spacing: 8,
                children: [
                  for (final p in PowerState.values)
                    ChoiceChip(
                      label: Text(p.label),
                      selected: _power == p,
                      onSelected: (_) => setState(() => _power = p),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ConditionFlag.values)
                    FilterChip(
                      label: Text(f.label),
                      selected: _condition.contains(f),
                      onSelected: (on) => setState(
                        () => on ? _condition.add(f) : _condition.remove(f),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _field(_notes, 'Other marks or notes', lines: 2),
              _field(
                _accessories,
                'Accessories received (charger, case, SIM, card)',
              ),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: camera ? _takePhoto : null,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Condition photo'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _photos.isEmpty
                          ? 'Photograph every side, and any damage, in front of the customer.'
                          : '${_photos.length} photo(s)',
                    ),
                  ),
                ],
              ),
              if (_photos.isNotEmpty)
                SizedBox(
                  height: 84,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in _photos)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, right: 8),
                          child: Image.file(File(p), height: 76),
                        ),
                    ],
                  ),
                ),

              _heading('Screen lock'),
              Wrap(
                spacing: 8,
                children: [
                  for (final k in LockKind.values)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: _lock == k,
                      onSelected: (_) => setState(() {
                        _lock = k;
                        _secret.clear();
                        _pattern = '';
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_lock == LockKind.pin || _lock == LockKind.password)
                _field(
                  _secret,
                  _lock.label,
                  keyboard: _lock == LockKind.pin ? TextInputType.number : null,
                  help:
                      'Never printed or messaged. Erased when the ticket closes.',
                ),
              if (_lock == LockKind.pattern)
                PatternPad(onChanged: (p) => setState(() => _pattern = p)),

              _heading('Money agreed at the counter'),
              _field(
                _estimate,
                'Estimate (if known now)',
                keyboard: TextInputType.number,
              ),
              _field(
                _fee,
                'Inspection fee if not repaired',
                keyboard: TextInputType.number,
                help:
                    'The most an unrepaired device can be charged. 0 if free.',
              ),
              _field(
                _advance,
                'Advance paid now',
                keyboard: TextInputType.number,
              ),
              Text('Amounts in ${currency.code}.'),

              _heading('Customer signs'),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _backupAck,
                onChanged: (v) => setState(() => _backupAck = v ?? false),
                title: const Text(
                  'Customer was told data may be lost during repair and to back it up',
                ),
              ),
              SignaturePad(onChanged: (s) => setState(() => _signature = s)),

              if (problems.isNotEmpty)
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Before this can be saved:',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        for (final p in problems) Text('• $p'),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: problems.isEmpty && !_saving ? _save : null,
                child: const Text('Save signed intake'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
