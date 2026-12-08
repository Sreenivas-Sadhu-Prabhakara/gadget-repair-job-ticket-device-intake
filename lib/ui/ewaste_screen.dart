import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/export.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// What the shop is holding for recycling — abandoned devices and replaced
/// parts — and who it was handed to.
class EwasteScreen extends StatefulWidget {
  const EwasteScreen({super.key});

  @override
  State<EwasteScreen> createState() => _EwasteScreenState();
}

class _EwasteScreenState extends State<EwasteScreen> {
  final Set<String> _picked = {};

  Future<void> _add() async {
    final what = TextEditingController();
    final count = TextEditingController(text: '1');
    final ticket = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Add to the register'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: what,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Item (e.g. replaced screen, swollen battery)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: count,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'How many'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ticket,
              decoration: const InputDecoration(
                labelText: 'From ticket (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final err = await BookScope.read(
      context,
    ).addEwaste(what.text, int.tryParse(count.text.trim()) ?? 0, ticket.text);
    if (mounted) showOutcome(context, err);
  }

  Future<void> _handOver() async {
    final to = TextEditingController();
    final reg = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Hand over ${_picked.length} item(s)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: to,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Recycler / collection agent',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reg,
              decoration: const InputDecoration(
                labelText: 'Their registration / authorisation no.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Record hand-over'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final err = await BookScope.read(
      context,
    ).handOverEwaste(Set.of(_picked), to.text, reg.text);
    if (err == null) setState(_picked.clear);
    if (mounted) showOutcome(context, err, done: 'Hand-over recorded');
  }

  @override
  Widget build(BuildContext context) {
    final book = BookScope.of(context).book;
    final items = book.ewaste.reversed.toList();
    final held = items.where((e) => e.isHeld).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('E-waste register'),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share),
            tooltip: 'Export CSV',
            onPressed: () => showMessageSheet(
              context,
              title: 'E-waste register (CSV)',
              text: ewasteCsv(book),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Add item'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
          children: [
            const Text(
              'Hand replaced parts and abandoned devices only to a registered '
              'recycler or authorised collection channel. India: E-Waste '
              '(Management) Rules, 2022. Philippines: RA 6969 and DENR rules on '
              'hazardous waste. Check current rules — this register records what '
              'you did; it does not verify anyone’s registration.',
            ),
            const SizedBox(height: 12),
            Text('$held held · ${items.length - held} handed over'),
            if (_picked.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(
                  onPressed: _handOver,
                  child: Text('Hand over ${_picked.length} selected'),
                ),
              ),
            const SizedBox(height: 8),
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Nothing on the register yet')),
              ),
            for (final e in items)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _picked.contains(e.id),
                onChanged: e.isHeld
                    ? (v) => setState(
                        () => v == true
                            ? _picked.add(e.id)
                            : _picked.remove(e.id),
                      )
                    : null,
                title: Text('${e.count} × ${e.description}'),
                subtitle: Text(
                  [
                    'Logged ${formatDate(e.loggedOn)}',
                    if (e.ticketNumber.isNotEmpty) e.ticketNumber,
                    if (!e.isHeld)
                      'to ${e.handedTo}${e.handedToRegNo.isEmpty ? '' : ' (${e.handedToRegNo})'} on ${formatDate(e.handedOverOn!)}',
                  ].join(' · '),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
