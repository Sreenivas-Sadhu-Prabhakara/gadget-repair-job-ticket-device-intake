import 'package:flutter_test/flutter_test.dart';
import 'package:repair_desk/domain/book.dart';
import 'package:repair_desk/domain/export.dart';
import 'package:repair_desk/domain/lock.dart';
import 'package:repair_desk/domain/messages.dart';
import 'package:repair_desk/domain/money.dart';
import 'package:repair_desk/domain/ticket.dart';
import 'package:repair_desk/domain/workflow.dart';

import 'fixtures.dart';

DateTime at(int days) => day0.add(Duration(days: days));

const shop = ShopSettings(
  shopName: 'Sri Mobile Care',
  shopPhone: '080 4123 4567',
  warrantyDays: 90,
);

Ticket readyTicket() {
  final (_, t) = openOne();
  final a = approve(
    giveEstimate(t, 180000, 'Display', Currency.inr, at(0)),
    ApprovalChannel.inPerson,
    Currency.inr,
    at(0),
  );
  return markReady(
    a,
    repaired: true,
    charge: 180000,
    warrantyDays: 90,
    currency: Currency.inr,
    now: at(3),
  );
}

void main() {
  test('the intake receipt records condition, identity and terms', () {
    final (_, t) = openOne();
    final r = intakeReceipt(shop, t);
    expect(r, contains('DEVICE INTAKE RECEIPT — JT-0001'));
    expect(r, contains('IMEI: 490154203237518'));
    expect(r, contains('- Screen scratched'));
    expect(r, contains('Accessories received: Charger, back case'));
    expect(r, contains('Inspection fee if not repaired: ₹200'));
    expect(r, contains('PIN given (not printed)'));
    expect(r, contains('Signed by Ramesh Kumar'));
    expect(r, contains('disposed of as e-waste after 90 days'));
  });

  test('no message ever contains the passcode', () {
    final pattern = openOne(
      with_: form(lock: LockKind.pattern, secret: '1-5-9-6'),
    ).$2;
    final pin = readyTicket();
    final texts = [
      intakeReceipt(shop, pin),
      intakeReceipt(shop, pattern),
      estimateRequest(shop, pin),
      readyForPickup(shop, pin),
      unclaimedReminder(shop, pin, at(40)),
      deliveryReceipt(shop, pin),
    ];
    for (final text in texts) {
      expect(text, isNot(contains('482915')));
      expect(text, isNot(contains('1-5-9-6')));
    }
  });

  test('the ready message carries the amount and the warranty terms', () {
    final m = readyForPickup(shop, readyTicket());
    expect(m, contains('repaired and ready for pickup at Sri Mobile Care'));
    expect(m, contains('Amount due: ₹1,800'));
    expect(m, contains('Repair warranty: 90 days'));
    expect(m, contains(ShopSettings.defaultWarrantyTerms));
    expect(m, contains('Call 080 4123 4567'));
  });

  test('an unrepaired device gets no warranty line', () {
    final (_, t) = openOne();
    final r = markReady(
      t,
      repaired: false,
      charge: 20000,
      warrantyDays: 90,
      currency: Currency.inr,
      now: at(1),
    );
    final m = readyForPickup(shop, r);
    expect(m, contains('it was not repaired'));
    expect(m, isNot(contains('warranty')));
  });

  test('the unclaimed reminder names the disposal date', () {
    final m = unclaimedReminder(shop, readyTicket(), at(33));
    expect(m, contains('ready for 30 days'));
    // Ready on day 3, disposal after 90 days -> day 93 = 11 Jun 2026.
    expect(m, contains('collected by 11 Jun 2026'));
    final late = unclaimedReminder(shop, readyTicket(), at(100));
    expect(late, contains('past our 90-day collection period'));
  });

  test('the estimate request asks for a yes or no', () {
    final (_, t) = openOne();
    final m = estimateRequest(
      shop,
      giveEstimate(t, 180000, 'Display damaged', Currency.inr, at(0)),
    );
    expect(m, contains('We found: Display damaged.'));
    expect(m, contains('₹1,800'));
    expect(m, contains('reply YES'));
  });

  group('CSV', () {
    test('fields with commas, quotes and formulas are made safe', () {
      expect(csvField('plain'), 'plain');
      expect(csvField('a,b'), '"a,b"');
      expect(csvField('say "hi"'), '"say ""hi"""');
      expect(csvField('=HYPERLINK("x")'), '"\'=HYPERLINK(""x"")"');
      expect(csvField('+91 98450'), '"\'+91 98450"');
    });

    test('the ticket export writes exact decimal amounts', () {
      final (book, _) = openOne();
      final b = book.withTicket(readyTicket());
      final csv = ticketsCsv(b).trim().split('\n');
      expect(csv, hasLength(2));
      expect(csv.first, startsWith('ticket,received,customer'));
      expect(csv.last, contains(',1800.00,1800.00,1800.00,0.00,yes,'));
      expect(csv.last, endsWith(',INR'));
    });

    test('the e-waste export lists hand-overs', () {
      final b = RepairBook.empty
          .addEwaste(
            EwasteItem(
              id: 'w1',
              loggedOn: day0,
              description: 'Old screen, cracked',
              count: 2,
            ),
          )
          .handOverEwaste({'w1'}, 'E-Parisaraa', 'KA/123', at(5));
      final csv = ewasteCsv(b).trim().split('\n');
      expect(
        csv.last,
        '10 Mar 2026,"Old screen, cracked",,2,E-Parisaraa,KA/123,15 Mar 2026',
      );
    });
  });
}
