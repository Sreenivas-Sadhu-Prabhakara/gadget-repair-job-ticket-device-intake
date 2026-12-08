import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:repair_desk/data/book_repository.dart';
import 'package:repair_desk/data/book_store.dart';
import 'package:repair_desk/domain/money.dart';
import 'package:repair_desk/domain/ticket.dart';
import 'package:repair_desk/domain/workflow.dart';
import 'package:repair_desk/main.dart';

import 'fixtures.dart';

/// The real widget tree over a book held in memory. The repository is the
/// "no storage" one, so no plugin is touched; screens and rules are real.
Future<BookStore> pumpApp(WidgetTester tester, {DateTime? now}) async {
  tester.view.physicalSize = const Size(480, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final store = BookStore(
    BookRepository.unavailable(),
    clock: () => now ?? day0,
  );
  await tester.pumpWidget(RepairDeskApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> enter(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

void main() {
  testWidgets('an empty shop invites the first intake', (tester) async {
    await pumpApp(tester);
    expect(find.text('Repair Desk'), findsOneWidget);
    expect(find.textContaining('No devices yet'), findsOneWidget);
    expect(find.text('New intake'), findsOneWidget);
    expect(
      find.textContaining('This phone gave the app no storage'),
      findsOneWidget,
    );
  });

  testWidgets('intake cannot be saved until checked and signed', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await tester.tap(find.text('New intake'));
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save signed intake');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await enter(tester, 'Name', 'Maria Santos');
    await enter(tester, 'Phone (for the pickup message)', '0917 123 4567');
    await enter(tester, 'Brand and model', 'Samsung A54');
    await enter(tester, 'IMEI', '490154203237519');
    expect(find.textContaining('fails its check digit'), findsWidgets);
    await enter(tester, 'IMEI', goodImei);
    expect(find.text('Check digit OK'), findsOneWidget);
    await enter(tester, 'Fault as the customer describes it', 'No charging');

    // Pattern lock: tapping 1 then 3 records 1-2-3, as the phone would.
    await tester.ensureVisible(find.text('Pattern'));
    await tester.tap(find.text('Pattern'));
    await tester.pump();
    for (final d in [1, 3, 6]) {
      await tester.ensureVisible(find.byKey(Key('dot-$d')));
      await tester.tap(find.byKey(Key('dot-$d')));
      await tester.pump();
    }
    expect(find.text('Pattern: 1-2-3-6'), findsOneWidget);

    await enter(tester, 'Inspection fee if not repaired', '150');
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    expect(find.text('• The customer signs the intake'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(store.book.tickets, isEmpty);

    final pad = find.byKey(const Key('signature-pad'));
    await tester.ensureVisible(pad);
    // A finger moving across the box: many small moves, like a real signature.
    final finger = await tester.startGesture(tester.getCenter(pad));
    for (var i = 0; i < 12; i++) {
      await finger.moveBy(Offset(12, i.isEven ? 14 : -14));
      await tester.pump();
    }
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('• '), findsNothing);

    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final t = store.book.tickets.single;
    expect(t.number, 'JT-0001');
    expect(t.lock.secret, '1-2-3-6');
    expect(t.intake.inspectionFee, 15000);
    expect(t.intakeSignature.strokes, isNotEmpty);

    // The receipt is offered straight away, with no passcode in it.
    expect(find.text('Intake receipt JT-0001'), findsOneWidget);
    expect(find.textContaining('Pattern given (not printed)'), findsOneWidget);
    expect(find.textContaining('1-2-3-6'), findsNothing);
    expect(
      find.textContaining('This app will not send anything'),
      findsOneWidget,
    );
  });

  testWidgets('a ticket shows the next step for its state', (tester) async {
    final store = await pumpApp(tester);
    final opened = await store.openTicket(form());
    await store.update(
      opened.id,
      (t, now) => giveEstimate(t, 180000, 'Display', Currency.inr, now),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('JT-0001  Ramesh Kumar'), findsOneWidget);
    await tester.tap(find.textContaining('JT-0001'));
    await tester.pumpAndSettle();

    expect(find.text('Awaiting approval'), findsOneWidget);
    expect(find.text('Customer approved'), findsOneWidget);
    expect(find.text('PIN (hidden)'), findsNothing);
    expect(find.textContaining('(hidden)'), findsOneWidget);
    expect(find.textContaining('482915'), findsNothing);

    await tester.tap(find.text('Customer approved'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WhatsApp'));
    await tester.pumpAndSettle();

    expect(store.book.tickets.single.status, TicketStatus.approved);
    expect(find.text('Start repair'), findsOneWidget);
    expect(
      find.textContaining('Customer approved ₹1,800 (WhatsApp)'),
      findsOneWidget,
    );
  });

  testWidgets('settings state what the app will not do', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('There is no cloud backup and no sync'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('What this app does not do'));
    expect(
      find.textContaining('does not check an IMEI against any blacklist'),
      findsOneWidget,
    );
  });

  testWidgets('the e-waste register names the rules to check', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byIcon(Icons.recycling));
    await tester.pumpAndSettle();
    expect(find.textContaining('E-Waste\n'), findsNothing);
    expect(find.textContaining('(Management) Rules, 2022'), findsOneWidget);
    expect(find.text('Nothing on the register yet'), findsOneWidget);
  });
}
