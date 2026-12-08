import 'package:flutter_test/flutter_test.dart';
import 'package:repair_desk/domain/book.dart';
import 'package:repair_desk/domain/dates.dart';
import 'package:repair_desk/domain/lock.dart';
import 'package:repair_desk/domain/money.dart';
import 'package:repair_desk/domain/ticket.dart';
import 'package:repair_desk/domain/workflow.dart';

import 'fixtures.dart';

const inr = Currency.inr;
DateTime at(int days) => day0.add(Duration(days: days));

Matcher fails(String fragment) => throwsA(
  isA<WorkflowError>().having((e) => e.message, 'message', contains(fragment)),
);

/// Received -> estimated -> approved, for ₹1,800.
Ticket approvedTicket() {
  final (_, t) = openOne();
  final e = giveEstimate(t, 180000, 'Display and port', inr, at(0));
  return approve(e, ApprovalChannel.whatsapp, inr, at(1));
}

void main() {
  group('intake form', () {
    test('a complete, signed form has no problems', () {
      expect(form().problems(), isEmpty);
    });

    test('each missing piece is named', () {
      expect(form(name: ' ').problems(), contains(contains('name')));
      expect(form(phone: '12').problems(), contains(contains('phone')));
      expect(form(model: '').problems(), contains(contains('model')));
      expect(form(fault: '').problems(), contains(contains('fault')));
      expect(form(ack: false).problems(), contains(contains('data loss')));
      expect(form(signature: const []).problems(), contains(contains('signs')));
      expect(
        form(
          signature: const [
            [(1, 1)],
          ],
        ).problems(),
        contains(contains('signs')),
        reason: 'a tap is not a signature',
      );
    });

    test('a mistyped IMEI blocks the save; a serial can stand in for none', () {
      expect(
        form(imei: '490154203237519').problems(),
        contains(contains('check digit')),
      );
      expect(form(imei: '').problems(), contains(contains('IMEI')));
      expect(form(imei: '', serial: 'R58N12ABC').problems(), isEmpty);
      expect(
        form(kind: DeviceKind.laptop, imei: '', serial: '').problems(),
        contains('Add the serial number'),
      );
    });

    test(
      'lock secrets are checked and patterns stored as the phone sees them',
      () {
        expect(form(secret: '12').problems(), contains(contains('PIN')));
        final f = form(lock: LockKind.pattern, secret: '1-3-6-9');
        expect(f.problems(), isEmpty);
        expect(f.storedSecret, '1-2-3-6-9');
        expect(form(lock: LockKind.notShared, secret: 'x').storedSecret, '');
      },
    );
  });

  group('estimates and approval', () {
    test('an estimate waits for approval, then is approved', () {
      final (_, t) = openOne();
      final e = giveEstimate(t, 180000, 'Display', inr, at(0));
      expect(e.status, TicketStatus.estimated);
      final a = approve(e, ApprovalChannel.phoneCall, inr, at(0));
      expect(a.status, TicketStatus.approved);
      expect(a.approvedAmount, 180000);
      expect(a.approvedVia, ApprovalChannel.phoneCall);
      expect(a.events.last.text, contains('₹1,800'));
    });

    test('raising the estimate above the approval needs approval again', () {
      final a = startRepair(approvedTicket(), at(2));
      final raised = giveEstimate(a, 240000, 'Board also faulty', inr, at(3));
      expect(raised.status, TicketStatus.estimated);
      expect(raised.approvedAmount, isNull);
      expect(raised.events.last.text, contains('needs the customer'));
      expect(
        () => markReady(
          raised,
          repaired: true,
          charge: 240000,
          warrantyDays: 30,
          currency: inr,
          now: at(4),
        ),
        fails('after the estimate is approved'),
      );
    });

    test('lowering it keeps the approval', () {
      final lower = giveEstimate(approvedTicket(), 150000, '', inr, at(2));
      expect(lower.status, TicketStatus.approved);
      expect(lower.approvedAmount, 180000);
    });

    test('a declined estimate can only come back unrepaired', () {
      final (_, t) = openOne();
      final d = decline(
        giveEstimate(t, 500000, '', inr, at(0)),
        ApprovalChannel.sms,
        at(1),
      );
      expect(d.declined, isTrue);
      expect(() => startRepair(d, at(1)), fails('approved'));
      final r = markReady(
        d,
        repaired: false,
        charge: 20000,
        warrantyDays: 30,
        currency: inr,
        now: at(2),
      );
      expect(r.status, TicketStatus.ready);
      expect(r.warrantyDays, 0, reason: 'no warranty on no repair');
    });

    test('approval without an estimate is refused', () {
      final (_, t) = openOne();
      expect(
        () => approve(t, ApprovalChannel.inPerson, inr, at(0)),
        fails('no estimate'),
      );
      expect(() => giveEstimate(t, 0, '', inr, at(0)), fails('above zero'));
    });
  });

  group('parts and repair', () {
    test('parts ordered then arrived', () {
      final p = orderParts(
        approvedTicket(),
        'Display, from Sri Mobiles',
        at(2),
      );
      expect(p.status, TicketStatus.awaitingParts);
      expect(p.partsNote, 'Display, from Sri Mobiles');
      final r = startRepair(p, at(5));
      expect(r.status, TicketStatus.inRepair);
      expect(r.events.last.text, contains('Parts arrived'));
    });

    test('parts cannot be ordered before approval', () {
      final (_, t) = openOne();
      expect(() => orderParts(t, '', at(0)), fails('approved'));
    });
  });

  group('ready', () {
    test('the charge may not exceed the approved amount', () {
      expect(
        () => markReady(
          approvedTicket(),
          repaired: true,
          charge: 180001,
          warrantyDays: 30,
          currency: inr,
          now: at(3),
        ),
        fails('₹1,800'),
      );
    });

    test('an unrepaired device is charged at most the inspection fee', () {
      final (_, t) = openOne();
      expect(
        () => markReady(
          t,
          repaired: false,
          charge: 30000,
          warrantyDays: 0,
          currency: inr,
          now: at(1),
        ),
        fails('₹200 inspection fee'),
      );
    });

    test('ready fixes charge, warranty and the shelf date', () {
      final r = markReady(
        approvedTicket(),
        repaired: true,
        charge: 175000,
        warrantyDays: 90,
        currency: inr,
        now: at(4),
      );
      expect(r.status, TicketStatus.ready);
      expect(r.finalCharge, 175000);
      expect(r.warrantyDays, 90);
      expect(r.readyAt, at(4));
      expect(daysWaiting(r, at(10)), 6);
    });
  });

  group('payments', () {
    test('advances before the charge, then no more than is due', () {
      final (_, t) = openOne();
      final adv = recordPayment(t, 50000, 'Advance', inr, at(0));
      expect(adv.paid, 50000);
      final a = approve(
        giveEstimate(adv, 180000, '', inr, at(0)),
        ApprovalChannel.inPerson,
        inr,
        at(0),
      );
      final r = markReady(
        a,
        repaired: true,
        charge: 180000,
        warrantyDays: 30,
        currency: inr,
        now: at(2),
      );
      expect(r.balanceDue, 130000);
      expect(() => recordPayment(r, 130001, '', inr, at(3)), fails('₹1,300'));
      expect(recordPayment(r, 130000, 'UPI', inr, at(3)).balanceDue, 0);
      expect(() => recordPayment(r, 0, '', inr, at(3)), fails('above zero'));
    });
  });

  group('hand-over', () {
    Ticket readyTicket({int charge = 180000}) => markReady(
      approvedTicket(),
      repaired: true,
      charge: charge,
      warrantyDays: 30,
      currency: inr,
      now: at(4),
    );

    test('needs the balance settled and a signature', () {
      final r = readyTicket();
      expect(() => deliver(r, scribble, inr, at(5)), fails('Collect ₹1,800'));
      final paid = recordPayment(r, 180000, '', inr, at(5));
      expect(() => deliver(paid, const [], inr, at(5)), fails('signs'));
    });

    test('delivery erases the passcode and starts the warranty', () {
      final paid = recordPayment(readyTicket(), 180000, '', inr, at(5));
      expect(paid.lock.holdsSecret, isTrue);
      final d = deliver(paid, scribble, inr, at(5));
      expect(d.status, TicketStatus.delivered);
      expect(d.lock.holdsSecret, isFalse);
      expect(d.lock.kind, LockKind.pin);
      expect(d.pickupSignature, isNotNull);
      expect(d.warrantyEnds, addDays(at(5), 30));
      expect(d.events.last.text, contains('warranty to'));
      expect(() => recordPayment(d, 100, '', inr, at(6)), fails('closed'));
    });

    test('an advance above the final charge is refunded at hand-over', () {
      final (_, t) = openOne();
      final adv = recordPayment(t, 100000, 'Advance', inr, at(0));
      final r = markReady(
        adv,
        repaired: false,
        charge: 20000,
        warrantyDays: 0,
        currency: inr,
        now: at(1),
      );
      expect(r.balanceDue, -80000);
      final d = deliver(r, scribble, inr, at(2));
      expect(d.paid, 20000);
      expect(d.payments.last.amount, -80000);
      expect(d.warrantyEnds, isNull);
    });
  });

  group('unclaimed devices', () {
    Ticket shelf() => markReady(
      approvedTicket(),
      repaired: true,
      charge: 180000,
      warrantyDays: 30,
      currency: inr,
      now: at(4),
    );

    test('pickup notices are counted', () {
      final n = recordPickupNotice(recordPickupNotice(shelf(), at(5)), at(20));
      expect(n.pickupNotices, 2);
      final (_, fresh) = openOne();
      expect(() => recordPickupNotice(fresh, at(1)), fails('ready'));
    });

    test('disposal needs the waiting period and the notices', () {
      final t = shelf();
      expect(
        () => dispose(t, afterDays: 90, minNotices: 2, now: at(50)),
        fails('policy is 90 days'),
      );
      expect(
        () => dispose(t, afterDays: 90, minNotices: 2, now: at(94)),
        fails('notice'),
      );
      final noticed = recordPickupNotice(recordPickupNotice(t, at(5)), at(40));
      final d = dispose(noticed, afterDays: 90, minNotices: 2, now: at(94));
      expect(d.status, TicketStatus.disposed);
      expect(d.lock.holdsSecret, isFalse);
    });
  });

  test('a passcode can be erased early, once', () {
    final (_, t) = openOne();
    final e = eraseSecret(t, at(1));
    expect(e.lock.holdsSecret, isFalse);
    expect(identical(eraseSecret(e, at(2)), e), isTrue);
  });

  test('ShopSettings rejects disposal before unclaimed', () {
    expect(const ShopSettings().problem(), isNull);
    expect(
      const ShopSettings(
        unclaimedAfterDays: 60,
        disposalAfterDays: 30,
      ).problem(),
      isNotNull,
    );
  });

  test('the worked example on the explainer page adds up', () {
    final (_, t0) = openOne(); // inspection fee ₹200
    expect(t0.balanceDue, 20000);
    var t = recordPayment(t0, 50000, 'Advance', inr, DateTime(2026, 3, 10));
    expect(t.balanceDue, -30000);
    t = approve(
      giveEstimate(t, 180000, 'Display', inr, DateTime(2026, 3, 11)),
      ApprovalChannel.whatsapp,
      inr,
      DateTime(2026, 3, 11),
    );
    expect(t.balanceDue, 130000);
    t = giveEstimate(t, 240000, 'Board too', inr, DateTime(2026, 3, 12));
    expect(t.status, TicketStatus.estimated);
    t = approve(t, ApprovalChannel.phoneCall, inr, DateTime(2026, 3, 12));
    expect(t.balanceDue, 190000);
    t = markReady(
      t,
      repaired: true,
      charge: 240000,
      warrantyDays: 30,
      currency: inr,
      now: DateTime(2026, 3, 14),
    );
    t = recordPayment(t, 190000, 'Cash', inr, DateTime(2026, 3, 15, 17));
    t = deliver(t, scribble, inr, DateTime(2026, 3, 15, 17));
    expect(t.balanceDue, 0);
    expect(t.lock.holdsSecret, isFalse);
    expect(t.warrantyEnds, DateTime.utc(2026, 4, 14));
  });
}
