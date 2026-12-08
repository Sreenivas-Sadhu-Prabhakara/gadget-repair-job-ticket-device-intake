/// CSV exports: the job register and the e-waste register. Amounts are written
/// as exact decimals from minor units.
library;

import 'book.dart';
import 'dates.dart';
import 'ticket.dart';

String csvField(String v) {
  final needsQuotes =
      v.contains(',') ||
      v.contains('"') ||
      v.contains('\n') ||
      v.contains('\r');
  // A leading = + - @ makes spreadsheets run the cell as a formula.
  final safe = RegExp(r'^[=+\-@]').hasMatch(v) ? "'$v" : v;
  return needsQuotes || safe != v ? '"${safe.replaceAll('"', '""')}"' : v;
}

String _row(List<String> cells) => cells.map(csvField).join(',');

String _amount(int? minor) {
  if (minor == null) return '';
  final neg = minor < 0 ? '-' : '';
  final a = minor.abs();
  return '$neg${a ~/ 100}.${(a % 100).toString().padLeft(2, '0')}';
}

String _date(DateTime? t) => t == null ? '' : formatDate(t);

String ticketsCsv(RepairBook book) {
  final lines = [
    _row([
      'ticket', 'received', 'customer', 'phone', 'device', 'brand_model', //
      'imei', 'serial', 'fault', 'status', 'estimate', 'approved',
      'final_charge', 'paid', 'repaired', 'ready', 'closed',
      'warranty_until', 'currency',
    ]),
  ];
  for (final t in book.tickets) {
    final i = t.intake;
    lines.add(
      _row([
        t.number,
        _date(t.receivedAt),
        i.customerName,
        i.customerPhone,
        i.kind.label,
        i.brandModel,
        i.imei,
        i.serial,
        i.fault,
        t.status.label,
        _amount(t.estimate),
        _amount(t.approvedAmount),
        _amount(t.finalCharge),
        _amount(t.paid),
        t.repaired == null ? '' : (t.repaired! ? 'yes' : 'no'),
        _date(t.readyAt),
        _date(t.closedAt),
        _date(t.warrantyEnds),
        book.currency.code,
      ]),
    );
  }
  return '${lines.join('\n')}\n';
}

String ewasteCsv(RepairBook book) {
  final lines = [
    _row([
      'logged_on', 'description', 'ticket', 'count', //
      'handed_to', 'handed_to_reg_no', 'handed_over_on',
    ]),
  ];
  for (final e in book.ewaste) {
    lines.add(
      _row([
        _date(e.loggedOn),
        e.description,
        e.ticketNumber,
        '${e.count}',
        e.handedTo,
        e.handedToRegNo,
        _date(e.handedOverOn),
      ]),
    );
  }
  return '${lines.join('\n')}\n';
}

/// Ticket statuses, in order, for the summary line.
String statusSummary(RepairBook book) => [
  for (final s in TicketStatus.values)
    if (book.tickets.any((t) => t.status == s))
      '${s.label}: ${book.tickets.where((t) => t.status == s).length}',
].join(' · ');
