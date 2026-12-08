import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:repair_desk/domain/book.dart';
import 'package:repair_desk/domain/money.dart';
import 'package:repair_desk/domain/ticket.dart';
import 'package:repair_desk/domain/workflow.dart';

import 'fixtures.dart';

DateTime at(int days) => day0.add(Duration(days: days));

void main() {
  test('tickets are numbered in sequence and the number never repeats', () {
    var (book, a) = openOne();
    final (b2, b) = book.open(form(name: 'Maria Santos'), 't2', at(1));
    expect(a.number, 'JT-0001');
    expect(b.number, 'JT-0002');
    expect(b2.nextNumber, 3);
  });

  test('opening refuses an invalid form and trims what it keeps', () {
    expect(
      () => RepairBook.empty.open(form(signature: const []), 't', day0),
      throwsA(isA<WorkflowError>()),
    );
    final (_, t) = RepairBook.empty.open(
      form(name: '  Ramesh  ', imei: '49-015420-323751-8'),
      't',
      day0,
    );
    expect(t.intake.customerName, 'Ramesh');
    expect(t.intake.imei, '490154203237518');
    expect(t.lock.secret, '482915');
    expect(t.events.single.status, TicketStatus.received);
  });

  group('lists', () {
    late RepairBook book;
    setUp(() {
      var (b, t1) = openOne();
      final (b2, t2) = b.open(form(name: 'Maria'), 't2', at(0));
      final (b3, _) = b2.open(form(name: 'Juan'), 't3', at(0));
      // t1 waiting for approval, t2 ready, t3 still received.
      b = b3.withTicket(giveEstimate(t1, 100000, '', Currency.inr, at(1)));
      book = b.withTicket(
        markReady(
          t2,
          repaired: false,
          charge: 0,
          warrantyDays: 0,
          currency: Currency.inr,
          now: at(1),
        ),
      );
    });

    test('filters and counts', () {
      expect(book.count(TicketFilter.active, at(2)), 2);
      expect(book.count(TicketFilter.approval, at(2)), 1);
      expect(book.count(TicketFilter.ready, at(2)), 1);
      expect(book.count(TicketFilter.unclaimed, at(2)), 0);
      // 30 days on the shelf: no longer "ready", now "unclaimed".
      expect(book.count(TicketFilter.ready, at(31)), 0);
      expect(book.count(TicketFilter.unclaimed, at(31)), 1);
    });

    test('search finds a ticket by name, number, phone or IMEI', () {
      expect(
        book.filtered(TicketFilter.closed, at(2), query: 'maria'),
        hasLength(1),
      );
      expect(
        book
            .filtered(TicketFilter.active, at(2), query: 'JT-0003')
            .single
            .intake
            .customerName,
        'Juan',
      );
      expect(
        book.filtered(TicketFilter.active, at(2), query: '98450 12345'),
        hasLength(3),
      );
      expect(
        book.filtered(TicketFilter.active, at(2), query: '3237518'),
        hasLength(3),
      );
      expect(
        book.filtered(TicketFilter.active, at(2), query: 'nobody'),
        isEmpty,
      );
    });

    test('passcodes held are counted', () {
      expect(book.secretsHeld, 3);
    });
  });

  test('disposing an abandoned ticket puts it on the e-waste register', () {
    var (book, t) = openOne();
    t = markReady(
      t,
      repaired: false,
      charge: 0,
      warrantyDays: 0,
      currency: Currency.inr,
      now: at(1),
    );
    t = recordPickupNotice(recordPickupNotice(t, at(2)), at(40));
    book = book.withTicket(t);
    expect(
      () => book.disposeTicket('t1', 'w1', at(50)),
      throwsA(isA<WorkflowError>()),
    );
    final after = book.disposeTicket('t1', 'w1', at(91));
    expect(after.ticketById('t1')!.status, TicketStatus.disposed);
    expect(after.ewaste.single.ticketNumber, 'JT-0001');
    expect(after.ewaste.single.isHeld, isTrue);

    final handed = after.handOverEwaste(
      {'w1'},
      'GreenTech Recyclers',
      'REG-123',
      at(95),
    );
    expect(handed.ewaste.single.isHeld, isFalse);
    expect(handed.ewaste.single.handedToRegNo, 'REG-123');
    expect(
      () => after.handOverEwaste({'w1'}, ' ', '', at(95)),
      throwsA(isA<WorkflowError>()),
    );
  });

  test('warrantyFor finds a delivered repair by IMEI until it expires', () {
    var (book, t) = openOne();
    t = approve(
      giveEstimate(t, 100000, '', Currency.inr, at(0)),
      ApprovalChannel.inPerson,
      Currency.inr,
      at(0),
    );
    t = markReady(
      t,
      repaired: true,
      charge: 100000,
      warrantyDays: 30,
      currency: Currency.inr,
      now: at(1),
    );
    t = recordPayment(t, 100000, '', Currency.inr, at(2));
    t = deliver(t, scribble, Currency.inr, at(2));
    book = book.withTicket(t);
    expect(book.warrantyFor('4901 5420 3237 518', at(20))?.number, 'JT-0001');
    expect(
      book.warrantyFor('490154203237518', at(32)),
      isNotNull,
      reason: 'last day covered',
    );
    expect(book.warrantyFor('490154203237518', at(33)), isNull);
    expect(book.warrantyFor('', at(20)), isNull);
  });

  test('the whole book survives a JSON round-trip', () {
    var (book, t) = openOne(
      with_: form(condition: {ConditionFlag.dents, ConditionFlag.waterDamage}),
    );
    t = recordPayment(
      giveEstimate(t, 99950, 'Battery', Currency.php, at(0)),
      20000,
      'GCash',
      Currency.php,
      at(0),
    );
    book = book
        .withTicket(t)
        .copyWith(
          settings: const ShopSettings(
            shopName: 'Kuya Fix',
            currency: Currency.php,
            warrantyDays: 60,
          ),
        )
        .addEwaste(
          EwasteItem(id: 'w1', loggedOn: at(1), description: 'Swollen battery'),
        );
    final back = RepairBook.fromJson(jsonDecode(jsonEncode(book.toJson())));
    expect(jsonEncode(back.toJson()), jsonEncode(book.toJson()));
    final t2 = back.tickets.single;
    expect(t2.intake.condition, {
      ConditionFlag.dents,
      ConditionFlag.waterDamage,
    });
    expect(t2.intakeSignature.strokes, scribble);
    expect(t2.estimate, 99950);
    expect(t2.paid, 20000);
    expect(back.settings.currency, Currency.php);
    expect(back.nextNumber, 2);
  });

  test('a damaged book is reported, not silently half-read', () {
    expect(() => RepairBook.fromJson('nope'), throwsFormatException);
    expect(
      () => RepairBook.fromJson({
        'tickets': [
          {'id': 1},
        ],
      }),
      throwsFormatException,
    );
  });
}
