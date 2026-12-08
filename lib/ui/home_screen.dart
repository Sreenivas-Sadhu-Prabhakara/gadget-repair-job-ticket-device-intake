import 'package:flutter/material.dart';

import '../domain/book.dart';
import '../domain/dates.dart';
import '../domain/money.dart';
import '../domain/ticket.dart';
import '../domain/workflow.dart';
import 'app_scope.dart';
import 'ewaste_screen.dart';
import 'intake_screen.dart';
import 'settings_screen.dart';
import 'ticket_screen.dart';

/// The counter view: what is in the shop, what is waiting for the customer,
/// and what has been left too long.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  TicketFilter _filter = TicketFilter.active;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = BookScope.of(context);
    final book = store.book;
    final now = store.now();
    final tickets = book.filtered(_filter, now, query: _query);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          book.settings.shopName.trim().isEmpty
              ? 'Repair Desk'
              : book.settings.shopName,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.recycling),
            tooltip: 'E-waste register',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const EwasteScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Shop settings and export',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const IntakeScreen()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('New intake'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (store.saveError != null || !store.isPersistent)
              Container(
                width: double.infinity,
                color: scheme.errorContainer,
                padding: const EdgeInsets.all(12),
                child: Text(
                  '${store.saveError ?? 'This phone gave the app no storage.'} '
                  'Keep a paper slip for now.',
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _Stat(
                    'Due on the shelf',
                    formatMoney(book.dueOnShelf(), book.currency),
                  ),
                  _Stat('Passcodes held', '${book.secretsHeld}'),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Ticket, name, phone, IMEI or serial',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            SizedBox(
              height: 56,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                children: [
                  for (final f in TicketFilter.values)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text('${f.label} (${book.count(f, now)})'),
                        selected: _query.isEmpty && f == _filter,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: tickets.isEmpty
                  ? _Empty(book.tickets.isEmpty, _query.isNotEmpty)
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: tickets.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) =>
                          _TicketTile(ticket: tickets[i], book: book, now: now),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$label: '),
        TextSpan(
          text: value,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.bookEmpty, this.searching);

  final bool bookEmpty;
  final bool searching;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        searching
            ? 'No ticket matches'
            : bookEmpty
            ? 'No devices yet. Tap “New intake” when a customer hands one over.'
            : 'Nothing in this list',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  );
}

class _TicketTile extends StatelessWidget {
  const _TicketTile({
    required this.ticket,
    required this.book,
    required this.now,
  });

  final Ticket ticket;
  final RepairBook book;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    final scheme = Theme.of(context).colorScheme;
    final unclaimed = book.isUnclaimed(t, now);
    final waiting = daysWaiting(t, now);
    final sub = [
      t.intake.brandModel,
      t.status.label + (t.declined ? ' (declined)' : ''),
      if (t.status == TicketStatus.ready) 'waiting $waiting d',
      if (!t.status.isOpen && t.closedAt != null) formatDate(t.closedAt!),
    ].join(' · ');
    return ListTile(
      title: Text('${t.number}  ${t.intake.customerName}'),
      subtitle: Text(sub),
      trailing: unclaimed
          ? Icon(Icons.warning_amber_rounded, color: scheme.error)
          : t.status.isOpen && t.balanceDue > 0
          ? Text(formatMoney(t.balanceDue, book.currency))
          : null,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => TicketScreen(ticketId: t.id)),
      ),
    );
  }
}
