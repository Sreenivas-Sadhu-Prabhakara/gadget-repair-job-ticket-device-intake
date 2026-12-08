/// The rules for moving a ticket from intake to pickup.
///
/// Every function takes a ticket and the current time and returns the next
/// ticket, or throws [WorkflowError] with a sentence the counter can read.
/// The money rules are the point: nothing is charged that the customer did not
/// agree to, and nothing leaves the counter without a signature.
library;

import 'dates.dart';
import 'imei.dart';
import 'lock.dart';
import 'money.dart';
import 'ticket.dart';

class WorkflowError implements Exception {
  const WorkflowError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The intake form as typed, before anything is saved.
class IntakeForm {
  const IntakeForm({
    required this.intake,
    required this.lockKind,
    required this.lockSecret,
    required this.signatureStrokes,
  });

  final Intake intake;
  final LockKind lockKind;
  final String lockSecret;
  final List<List<(int, int)>> signatureStrokes;

  /// Everything that stops this form becoming a ticket. Empty means saveable.
  List<String> problems() {
    final i = intake;
    final out = <String>[];
    if (i.customerName.trim().isEmpty) out.add('Add the customer’s name');
    final digits = i.customerPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7 || digits.length > 15) {
      out.add('Add a phone number to reach the customer (7 to 15 digits)');
    }
    if (i.brandModel.trim().isEmpty) out.add('Add the brand and model');
    if (i.fault.trim().isEmpty) out.add('Write down the fault as reported');

    final imei = checkImei(i.imei);
    final imeiError = imeiProblem(imei);
    if (imeiError != null) out.add(imeiError);
    final hasId = imeiAcceptable(imei) || i.serial.trim().isNotEmpty;
    if (!hasId) {
      out.add(
        i.kind.hasImei
            ? 'Add the IMEI, or the serial number if the IMEI cannot be read'
            : 'Add the serial number',
      );
    }

    // Patterns are checked as stored: the pad adds crossed dots like a phone.
    final lockError = lockProblem(
      lockKind,
      lockKind == LockKind.pattern ? storedSecret : lockSecret,
    );
    if (lockError != null) out.add(lockError);
    if (i.inspectionFee < 0 || i.inspectionFee > maxAmountMinor) {
      out.add('Check the inspection fee');
    }
    if (!i.dataBackupAcknowledged) {
      out.add('Tell the customer about data loss and tick the box');
    }
    if (Signature.isBlank(signatureStrokes)) {
      out.add('The customer signs the intake');
    }
    return out;
  }

  /// The secret as it will be stored: patterns in the phone's own order.
  String get storedSecret => switch (lockKind) {
    LockKind.none || LockKind.notShared => '',
    LockKind.pin => lockSecret.trim(),
    LockKind.password => lockSecret,
    LockKind.pattern => formatPattern(
      normalizePattern(parsePattern(lockSecret)),
    ),
  };
}

Ticket _move(Ticket t, TicketStatus to, String text, DateTime now) =>
    t.copyWith(
      status: to,
      events: [
        ...t.events,
        TicketEvent(at: now, text: text, status: to),
      ],
    );

Ticket _log(Ticket t, String text, DateTime now) => t.copyWith(
  events: [
    ...t.events,
    TicketEvent(at: now, text: text),
  ],
);

void _requireOpen(Ticket t) {
  if (!t.status.isOpen) {
    throw WorkflowError('Ticket ${t.number} is closed');
  }
}

const _workStates = {
  TicketStatus.approved,
  TicketStatus.awaitingParts,
  TicketStatus.inRepair,
};

/// Gives or revises the estimate.
///
/// Raising it above what the customer already approved sends the ticket back
/// for approval — the commonest pickup dispute is "you said ₹1,500".
Ticket giveEstimate(
  Ticket t,
  int amount,
  String diagnosis,
  Currency c,
  DateTime now,
) {
  _requireOpen(t);
  if (t.status == TicketStatus.ready) {
    throw const WorkflowError('The device is already marked ready');
  }
  if (amount <= 0 || amount > maxAmountMinor) {
    throw const WorkflowError('An estimate is an amount above zero');
  }
  final note = diagnosis.trim();
  final money = formatMoney(amount, c);
  final withDiag = t.copyWith(
    estimate: amount,
    diagnosis: note.isEmpty ? t.diagnosis : note,
    declined: false,
  );
  if (_workStates.contains(t.status)) {
    final approved = t.approvedAmount ?? 0;
    if (amount <= approved) {
      return _log(
        withDiag,
        'Estimate revised to $money (within approval)',
        now,
      );
    }
    return _move(
      withDiag.copyWith(approvedAmount: () => null, approvedVia: () => null),
      TicketStatus.estimated,
      'Estimate raised from ${formatMoney(approved, c)} to $money — '
      'needs the customer’s approval again',
      now,
    );
  }
  return _move(withDiag, TicketStatus.estimated, 'Estimate $money', now);
}

Ticket approve(Ticket t, ApprovalChannel via, Currency c, DateTime now) {
  if (t.status != TicketStatus.estimated || t.estimate == null) {
    throw const WorkflowError('There is no estimate waiting for approval');
  }
  return _move(
    t.copyWith(
      approvedAmount: () => t.estimate,
      approvedVia: () => via,
      declined: false,
    ),
    TicketStatus.approved,
    'Customer approved ${formatMoney(t.estimate!, c)} (${via.label})',
    now,
  );
}

/// The customer said no. The device can only go back unrepaired, or get a new
/// estimate.
Ticket decline(Ticket t, ApprovalChannel via, DateTime now) {
  if (t.status != TicketStatus.estimated) {
    throw const WorkflowError('There is no estimate waiting for approval');
  }
  return _log(
    t.copyWith(declined: true),
    'Customer declined the estimate (${via.label})',
    now,
  );
}

Ticket orderParts(Ticket t, String note, DateTime now) {
  if (t.status != TicketStatus.approved && t.status != TicketStatus.inRepair) {
    throw const WorkflowError('Order parts after the estimate is approved');
  }
  final what = note.trim();
  return _move(
    t.copyWith(partsNote: what),
    TicketStatus.awaitingParts,
    what.isEmpty ? 'Parts ordered' : 'Parts ordered: $what',
    now,
  );
}

Ticket startRepair(Ticket t, DateTime now) {
  if (t.status != TicketStatus.approved &&
      t.status != TicketStatus.awaitingParts) {
    throw const WorkflowError(
      'Start the repair after the estimate is approved',
    );
  }
  final text = t.status == TicketStatus.awaitingParts
      ? 'Parts arrived, repair started'
      : 'Repair started';
  return _move(t, TicketStatus.inRepair, text, now);
}

/// Fixes the final charge and puts the device on the pickup shelf.
///
/// Repaired: the charge may not exceed the approved amount. Not repaired: it
/// may not exceed the inspection fee the customer signed for at intake.
Ticket markReady(
  Ticket t, {
  required bool repaired,
  required int charge,
  required int warrantyDays,
  required Currency currency,
  required DateTime now,
}) {
  _requireOpen(t);
  if (t.status == TicketStatus.ready) {
    throw const WorkflowError('The device is already marked ready');
  }
  if (charge < 0) throw const WorkflowError('A charge cannot be negative');
  if (repaired) {
    if (!_workStates.contains(t.status)) {
      throw const WorkflowError(
        'A device can be marked repaired only after the estimate is approved',
      );
    }
    final approved = t.approvedAmount ?? 0;
    if (charge > approved) {
      throw WorkflowError(
        'The charge is above the ${formatMoney(approved, currency)} the '
        'customer approved — revise the estimate and get approval first',
      );
    }
    if (warrantyDays < 0 || warrantyDays > 3650) {
      throw const WorkflowError('Warranty days must be between 0 and 3650');
    }
  } else if (charge > t.intake.inspectionFee) {
    throw WorkflowError(
      'An unrepaired device can be charged at most the '
      '${formatMoney(t.intake.inspectionFee, currency)} inspection fee '
      'agreed at intake',
    );
  }
  return _move(
    t.copyWith(
      repaired: repaired,
      finalCharge: charge,
      warrantyDays: repaired ? warrantyDays : 0,
      readyAt: now,
    ),
    TicketStatus.ready,
    repaired
        ? 'Repaired, ready for pickup — ${formatMoney(charge, currency)}'
        : 'Not repaired, ready to return — ${formatMoney(charge, currency)}',
    now,
  );
}

Ticket recordPayment(
  Ticket t,
  int amount,
  String note,
  Currency c,
  DateTime now,
) {
  _requireOpen(t);
  if (amount <= 0 || amount > maxAmountMinor) {
    throw const WorkflowError('A payment is an amount above zero');
  }
  if (t.finalCharge != null && amount > t.balanceDue) {
    throw WorkflowError(
      'Only ${formatMoney(t.balanceDue < 0 ? 0 : t.balanceDue, c)} is due',
    );
  }
  return _log(
    t.copyWith(
      payments: [
        ...t.payments,
        Payment(at: now, amount: amount, note: note.trim()),
      ],
    ),
    'Paid ${formatMoney(amount, c)}${note.trim().isEmpty ? '' : ' — ${note.trim()}'}',
    now,
  );
}

/// Records that the customer was told the device is waiting.
Ticket recordPickupNotice(Ticket t, DateTime now) {
  if (t.status != TicketStatus.ready) {
    throw const WorkflowError('Only a device that is ready can be collected');
  }
  return _log(
    t.copyWith(pickupNotices: t.pickupNotices + 1),
    'Pickup notice ${t.pickupNotices + 1} sent',
    now,
  );
}

/// Hands the device back. Needs the balance settled and the customer's
/// signature; refunds any advance above the final charge; erases the passcode.
Ticket deliver(
  Ticket t,
  List<List<(int, int)>> signature,
  Currency c,
  DateTime now,
) {
  if (t.status != TicketStatus.ready) {
    throw const WorkflowError('Mark the device ready before handing it over');
  }
  if (t.balanceDue > 0) {
    throw WorkflowError(
      'Collect ${formatMoney(t.balanceDue, c)} before handing the device over',
    );
  }
  if (Signature.isBlank(signature)) {
    throw const WorkflowError('The customer signs for the device at pickup');
  }
  var next = t;
  if (t.balanceDue < 0) {
    final refund = -t.balanceDue;
    next = _log(
      next.copyWith(
        payments: [
          ...next.payments,
          Payment(at: now, amount: -refund, note: 'Refund of excess advance'),
        ],
      ),
      'Refunded ${formatMoney(refund, c)} of advance',
      now,
    );
  }
  next = next.copyWith(
    lock: t.lock.erased(now),
    closedAt: now,
    pickupSignature: Signature(strokes: signature, signedAt: now),
  );
  final warranty = next.repaired == true && next.warrantyDays > 0
      ? ', warranty to ${formatDate(addDays(now, next.warrantyDays))}'
      : '';
  return _move(
    next,
    TicketStatus.delivered,
    'Handed over, signed by customer$warranty',
    now,
  );
}

/// Days a ready device has been waiting on the shelf.
int daysWaiting(Ticket t, DateTime now) =>
    t.status == TicketStatus.ready && t.readyAt != null
    ? daysBetween(t.readyAt!, now)
    : 0;

/// Closes an abandoned ticket under the shop's own written policy.
///
/// Only after the device has waited [afterDays] and the customer has been
/// told at least [minNotices] times. Whether the shop may then dispose of the
/// device is a question of local law, not of this app.
Ticket dispose(
  Ticket t, {
  required int afterDays,
  required int minNotices,
  required DateTime now,
}) {
  if (t.status != TicketStatus.ready) {
    throw const WorkflowError('Only an uncollected device can be disposed of');
  }
  final waited = daysWaiting(t, now);
  if (waited < afterDays) {
    throw WorkflowError(
      'Waiting $waited days; your policy is $afterDays days before disposal',
    );
  }
  if (t.pickupNotices < minNotices) {
    throw WorkflowError(
      'Send at least $minNotices pickup notice(s) first '
      '(${t.pickupNotices} sent)',
    );
  }
  return _move(
    t.copyWith(lock: t.lock.erased(now), closedAt: now),
    TicketStatus.disposed,
    'Unclaimed after $waited days and ${t.pickupNotices} notice(s); '
    'moved to the e-waste register',
    now,
  );
}

Ticket addNote(Ticket t, String text, DateTime now) {
  if (text.trim().isEmpty) throw const WorkflowError('Write the note first');
  return _log(t, text.trim(), now);
}

/// Wipes the passcode early, for example once the device has been tested.
Ticket eraseSecret(Ticket t, DateTime now) {
  if (!t.lock.holdsSecret) return t;
  return _log(t.copyWith(lock: t.lock.erased(now)), 'Passcode erased', now);
}
