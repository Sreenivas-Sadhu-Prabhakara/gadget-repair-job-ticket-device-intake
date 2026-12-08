/// The words the shop hands to the customer: the signed intake receipt, the
/// estimate request, the ready-for-pickup message with the repair-warranty
/// terms, the unclaimed reminder and the delivery receipt.
///
/// Plain text, so it can go out by SMS, WhatsApp or a printed slip. The
/// device passcode never appears in any of them.
library;

import 'book.dart';
import 'dates.dart';
import 'money.dart';
import 'ticket.dart';
import 'workflow.dart';

String _shopLine(ShopSettings s) => [
  s.displayName,
  if (s.shopPhone.trim().isNotEmpty) s.shopPhone.trim(),
].join(' · ');

/// The receipt the customer keeps from the counter.
String intakeReceipt(ShopSettings s, Ticket t) {
  final i = t.intake;
  final c = s.currency;
  final b = StringBuffer()
    ..writeln(_shopLine(s))
    ..writeln('DEVICE INTAKE RECEIPT — ${t.number}')
    ..writeln('Received: ${formatDateTime(t.receivedAt)}')
    ..writeln()
    ..writeln('Customer: ${i.customerName} (${i.customerPhone})')
    ..writeln('Device: ${i.kind.label}, ${i.brandModel}')
    ..writeln(
      [
        if (i.imei.isNotEmpty) 'IMEI: ${i.imei}',
        if (i.serial.isNotEmpty) 'Serial: ${i.serial}',
        if (i.colour.isNotEmpty) 'Colour: ${i.colour}',
      ].join('  '),
    )
    ..writeln('Fault reported: ${i.fault}')
    ..writeln()
    ..writeln('Condition at intake: ${i.power.label}');
  if (i.condition.isEmpty) {
    b.writeln('- No visible damage noted');
  } else {
    for (final f in ConditionFlag.values.where(i.condition.contains)) {
      b.writeln('- ${f.label}');
    }
  }
  if (i.conditionNotes.isNotEmpty) b.writeln('Notes: ${i.conditionNotes}');
  b
    ..writeln('Photos taken: ${i.photoPaths.length}')
    ..writeln(
      'Accessories received: ${i.accessories.isEmpty ? 'None' : i.accessories}',
    )
    ..writeln('Lock: ${t.lock.publicLabel}')
    ..writeln();
  if (t.estimate != null) {
    b.writeln('Estimate: ${formatMoney(t.estimate!, c)}');
  }
  b.writeln(
    'Inspection fee if not repaired: ${formatMoney(i.inspectionFee, c)}',
  );
  if (t.paid > 0) b.writeln('Advance paid: ${formatMoney(t.paid, c)}');
  b
    ..writeln()
    ..writeln('Terms: ${s.intakeTerms}')
    ..writeln(
      'Uncollected devices: shown as unclaimed after '
      '${s.unclaimedAfterDays} days; may be disposed of as e-waste after '
      '${s.disposalAfterDays} days and ${s.minNoticesBeforeDisposal} notice(s).',
    )
    ..writeln(
      'Customer was told to back up data: '
      '${i.dataBackupAcknowledged ? 'Yes' : 'No'}',
    )
    ..writeln()
    ..writeln(
      'Signed by ${i.customerName} on ${formatDateTime(t.intakeSignature.signedAt)}.',
    )
    ..write('Bring this receipt (${t.number}) to collect the device.');
  return b.toString();
}

String estimateRequest(ShopSettings s, Ticket t) {
  final c = s.currency;
  final diag = t.diagnosis.isEmpty ? '' : ' We found: ${t.diagnosis}.';
  return 'Hello ${t.intake.customerName}, this is ${s.displayName} about your '
      '${t.intake.brandModel} (${t.number}).$diag '
      'The repair will cost ${formatMoney(t.estimate ?? 0, c)}. '
      'Please reply YES to go ahead or NO to collect it unrepaired'
      '${t.intake.inspectionFee > 0 ? ' (inspection fee ${formatMoney(t.intake.inspectionFee, c)})' : ''}.';
}

/// The ready-for-pickup message, with the warranty-on-repair terms.
String readyForPickup(ShopSettings s, Ticket t) {
  final c = s.currency;
  final due = t.balanceDue > 0 ? t.balanceDue : 0;
  final b = StringBuffer(
    'Hello ${t.intake.customerName}, your ${t.intake.brandModel} '
    '(${t.number}) ',
  );
  if (t.repaired == true) {
    b.write('is repaired and ready for pickup at ${s.displayName}. ');
  } else {
    b.write('is ready to collect from ${s.displayName}; it was not repaired. ');
  }
  b.write('Amount due: ${formatMoney(due, c)}. ');
  if (t.repaired == true && t.warrantyDays > 0) {
    b.write(
      'Repair warranty: ${t.warrantyDays} days from the day you collect it. '
      '${s.warrantyTerms} ',
    );
  }
  b.write(
    'Please bring your receipt ${t.number}. Devices not collected within '
    '${s.disposalAfterDays} days may be disposed of as e-waste.',
  );
  if (s.shopPhone.trim().isNotEmpty) b.write(' Call ${s.shopPhone.trim()}.');
  return b.toString();
}

String unclaimedReminder(ShopSettings s, Ticket t, DateTime now) {
  final waited = daysWaiting(t, now);
  final left = s.disposalAfterDays - waited;
  final when = left > 0
      ? 'If it is not collected by '
            '${formatDate(addDays(now, left))}, it may be disposed of as '
            'e-waste under our policy.'
      : 'It is past our ${s.disposalAfterDays}-day collection period and may '
            'be disposed of as e-waste.';
  return 'Reminder from ${s.displayName}: your ${t.intake.brandModel} '
      '(${t.number}) has been ready for $waited days. '
      'Amount due: ${formatMoney(t.balanceDue > 0 ? t.balanceDue : 0, s.currency)}. '
      '$when Please collect it or call us'
      '${s.shopPhone.trim().isEmpty ? '' : ' on ${s.shopPhone.trim()}'}.';
}

String deliveryReceipt(ShopSettings s, Ticket t) {
  final c = s.currency;
  final ends = t.warrantyEnds;
  final b = StringBuffer()
    ..writeln(_shopLine(s))
    ..writeln('DELIVERY RECEIPT — ${t.number}')
    ..writeln('Handed over: ${formatDateTime(t.closedAt ?? DateTime.now())}')
    ..writeln('Customer: ${t.intake.customerName}')
    ..writeln('Device: ${t.intake.deviceLine}')
    ..writeln('Result: ${t.repaired == true ? 'Repaired' : 'Not repaired'}')
    ..writeln('Charge: ${formatMoney(t.finalCharge ?? 0, c)}')
    ..writeln('Paid: ${formatMoney(t.paid, c)}');
  if (ends != null) {
    b
      ..writeln('Repair warranty until: ${formatDate(ends)}')
      ..writeln(s.warrantyTerms);
  }
  b.write('Received in the condition shown, signed by the customer.');
  return b.toString();
}
