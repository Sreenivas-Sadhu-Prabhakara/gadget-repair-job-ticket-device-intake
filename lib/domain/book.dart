/// The shop's whole book: its settings, every job ticket, and the e-waste
/// register. Immutable; every change returns a new book.
library;

import 'dates.dart';
import 'imei.dart';
import 'lock.dart';
import 'money.dart';
import 'ticket.dart';
import 'workflow.dart';

/// Shop policy. Every number here is the shop's own choice, not a legal
/// figure — the app suggests defaults and the shop owns them.
class ShopSettings {
  const ShopSettings({
    this.shopName = '',
    this.shopPhone = '',
    this.currency = Currency.inr,
    this.warrantyDays = 30,
    this.unclaimedAfterDays = 30,
    this.disposalAfterDays = 90,
    this.minNoticesBeforeDisposal = 2,
    this.warrantyTerms = defaultWarrantyTerms,
    this.intakeTerms = defaultIntakeTerms,
  });

  static const String defaultWarrantyTerms =
      'Warranty covers the same fault and the parts we replaced. It does not '
      'cover physical or liquid damage after pickup, or a device opened by '
      'anyone else.';

  static const String defaultIntakeTerms =
      'We are not responsible for data on the device; back it up before '
      'repair. Devices not collected within the period below may be disposed '
      'of as e-waste after notice.';

  final String shopName;
  final String shopPhone;
  final Currency currency;

  /// Days of repair warranty from pickup (shop policy).
  final int warrantyDays;

  /// After this many days on the shelf a ready device shows as unclaimed.
  final int unclaimedAfterDays;

  /// After this many days (and notices) an unclaimed device may be closed out
  /// to the e-waste register — the shop's written policy; check local law.
  final int disposalAfterDays;
  final int minNoticesBeforeDisposal;

  final String warrantyTerms;
  final String intakeTerms;

  String get displayName => shopName.trim().isEmpty ? 'Our shop' : shopName;

  ShopSettings copyWith({
    String? shopName,
    String? shopPhone,
    Currency? currency,
    int? warrantyDays,
    int? unclaimedAfterDays,
    int? disposalAfterDays,
    int? minNoticesBeforeDisposal,
    String? warrantyTerms,
    String? intakeTerms,
  }) => ShopSettings(
    shopName: shopName ?? this.shopName,
    shopPhone: shopPhone ?? this.shopPhone,
    currency: currency ?? this.currency,
    warrantyDays: warrantyDays ?? this.warrantyDays,
    unclaimedAfterDays: unclaimedAfterDays ?? this.unclaimedAfterDays,
    disposalAfterDays: disposalAfterDays ?? this.disposalAfterDays,
    minNoticesBeforeDisposal:
        minNoticesBeforeDisposal ?? this.minNoticesBeforeDisposal,
    warrantyTerms: warrantyTerms ?? this.warrantyTerms,
    intakeTerms: intakeTerms ?? this.intakeTerms,
  );

  /// Null when the numbers make sense together.
  String? problem() {
    if (warrantyDays < 0 || warrantyDays > 3650) {
      return 'Warranty days must be 0 to 3650';
    }
    if (unclaimedAfterDays < 1) return 'Unclaimed after must be at least 1 day';
    if (disposalAfterDays < unclaimedAfterDays) {
      return 'Disposal cannot come before a device counts as unclaimed';
    }
    if (minNoticesBeforeDisposal < 1) {
      return 'Send at least one notice before disposal';
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'shopName': shopName,
    'shopPhone': shopPhone,
    'currency': currency.code,
    'warrantyDays': warrantyDays,
    'unclaimedAfterDays': unclaimedAfterDays,
    'disposalAfterDays': disposalAfterDays,
    'minNoticesBeforeDisposal': minNoticesBeforeDisposal,
    'warrantyTerms': warrantyTerms,
    'intakeTerms': intakeTerms,
  };

  static ShopSettings fromJson(Object? json) {
    if (json is! Map) return const ShopSettings();
    int n(String k, int d) => (json[k] as num?)?.toInt() ?? d;
    return ShopSettings(
      shopName: (json['shopName'] as String?) ?? '',
      shopPhone: (json['shopPhone'] as String?) ?? '',
      currency: Currency.fromCode(json['currency'] as String?),
      warrantyDays: n('warrantyDays', 30),
      unclaimedAfterDays: n('unclaimedAfterDays', 30),
      disposalAfterDays: n('disposalAfterDays', 90),
      minNoticesBeforeDisposal: n('minNoticesBeforeDisposal', 2),
      warrantyTerms: (json['warrantyTerms'] as String?) ?? defaultWarrantyTerms,
      intakeTerms: (json['intakeTerms'] as String?) ?? defaultIntakeTerms,
    );
  }
}

/// One line of the e-waste register: an abandoned device, or replaced parts,
/// held until handed to a recycler or collection agent.
class EwasteItem {
  const EwasteItem({
    required this.id,
    required this.loggedOn,
    required this.description,
    this.ticketNumber = '',
    this.count = 1,
    this.handedTo = '',
    this.handedToRegNo = '',
    this.handedOverOn,
  });

  final String id;
  final DateTime loggedOn;
  final String description;
  final String ticketNumber;
  final int count;

  /// Who took it away, and their registration or authorisation number as they
  /// gave it — the app does not check it against any register.
  final String handedTo;
  final String handedToRegNo;
  final DateTime? handedOverOn;

  bool get isHeld => handedOverOn == null;

  EwasteItem handedOver(String to, String regNo, DateTime on) => EwasteItem(
    id: id,
    loggedOn: loggedOn,
    description: description,
    ticketNumber: ticketNumber,
    count: count,
    handedTo: to.trim(),
    handedToRegNo: regNo.trim(),
    handedOverOn: on,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'loggedOn': loggedOn.toIso8601String(),
    'description': description,
    'ticketNumber': ticketNumber,
    'count': count,
    'handedTo': handedTo,
    'handedToRegNo': handedToRegNo,
    'handedOverOn': ?handedOverOn?.toIso8601String(),
  };

  static EwasteItem fromJson(Map json) => EwasteItem(
    id: json['id'] as String,
    loggedOn: DateTime.parse(json['loggedOn'] as String),
    description: json['description'] as String,
    ticketNumber: (json['ticketNumber'] as String?) ?? '',
    count: ((json['count'] as num?) ?? 1).toInt(),
    handedTo: (json['handedTo'] as String?) ?? '',
    handedToRegNo: (json['handedToRegNo'] as String?) ?? '',
    handedOverOn: DateTime.tryParse((json['handedOverOn'] as String?) ?? ''),
  );
}

/// Which list a ticket shows up in on the home screen.
enum TicketFilter {
  active('In the shop'),
  approval('Awaiting approval'),
  ready('Ready'),
  unclaimed('Unclaimed'),
  closed('Closed');

  const TicketFilter(this.label);

  final String label;
}

class RepairBook {
  const RepairBook({
    this.settings = const ShopSettings(),
    this.tickets = const [],
    this.ewaste = const [],
    this.nextNumber = 1,
  });

  static const RepairBook empty = RepairBook();

  final ShopSettings settings;
  final List<Ticket> tickets;
  final List<EwasteItem> ewaste;

  /// The next job number. Only ever goes up, so a number is never reused even
  /// if a ticket is deleted.
  final int nextNumber;

  Currency get currency => settings.currency;

  static String formatNumber(int n) => 'JT-${n.toString().padLeft(4, '0')}';

  Ticket? ticketById(String id) {
    for (final t in tickets) {
      if (t.id == id) return t;
    }
    return null;
  }

  RepairBook copyWith({
    ShopSettings? settings,
    List<Ticket>? tickets,
    List<EwasteItem>? ewaste,
    int? nextNumber,
  }) => RepairBook(
    settings: settings ?? this.settings,
    tickets: tickets ?? this.tickets,
    ewaste: ewaste ?? this.ewaste,
    nextNumber: nextNumber ?? this.nextNumber,
  );

  /// Turns a signed intake form into ticket `JT-nnnn`.
  (RepairBook, Ticket) open(IntakeForm form, String id, DateTime now) {
    final problems = form.problems();
    if (problems.isNotEmpty) throw WorkflowError(problems.first);
    final i = form.intake;
    final imei = normalizeImei(i.imei);
    final intake = Intake(
      customerName: i.customerName.trim(),
      customerPhone: i.customerPhone.trim(),
      kind: i.kind,
      brandModel: i.brandModel.trim(),
      imei: imei,
      serial: i.serial.trim(),
      colour: i.colour.trim(),
      fault: i.fault.trim(),
      condition: i.condition,
      power: i.power,
      conditionNotes: i.conditionNotes.trim(),
      accessories: i.accessories.trim(),
      photoPaths: i.photoPaths,
      inspectionFee: i.inspectionFee,
      dataBackupAcknowledged: i.dataBackupAcknowledged,
    );
    final ticket = Ticket(
      id: id,
      number: formatNumber(nextNumber),
      receivedAt: now,
      intake: intake,
      lock: DeviceLock(kind: form.lockKind, secret: form.storedSecret),
      intakeSignature: Signature(strokes: form.signatureStrokes, signedAt: now),
      events: [
        TicketEvent(
          at: now,
          text: 'Received and signed for at the counter',
          status: TicketStatus.received,
        ),
      ],
    );
    return (
      copyWith(tickets: [...tickets, ticket], nextNumber: nextNumber + 1),
      ticket,
    );
  }

  RepairBook withTicket(Ticket t) =>
      copyWith(tickets: [for (final x in tickets) x.id == t.id ? t : x]);

  /// Closes an abandoned device under shop policy and logs it for recycling.
  RepairBook disposeTicket(String ticketId, String ewasteId, DateTime now) {
    final t = ticketById(ticketId);
    if (t == null) throw const WorkflowError('No such ticket');
    final closed = dispose(
      t,
      afterDays: settings.disposalAfterDays,
      minNotices: settings.minNoticesBeforeDisposal,
      now: now,
    );
    return withTicket(closed).addEwaste(
      EwasteItem(
        id: ewasteId,
        loggedOn: now,
        description: 'Unclaimed ${t.intake.deviceLine}',
        ticketNumber: t.number,
      ),
    );
  }

  RepairBook addEwaste(EwasteItem item) {
    if (item.description.trim().isEmpty) {
      throw const WorkflowError('Describe the item');
    }
    if (item.count < 1) throw const WorkflowError('Count at least one item');
    return copyWith(ewaste: [...ewaste, item]);
  }

  /// Records one hand-over of the given held items to a recycler.
  RepairBook handOverEwaste(
    Set<String> ids,
    String to,
    String regNo,
    DateTime on,
  ) {
    if (to.trim().isEmpty) {
      throw const WorkflowError('Name who the items were handed to');
    }
    if (ids.isEmpty) throw const WorkflowError('Pick the items handed over');
    return copyWith(
      ewaste: [
        for (final e in ewaste)
          ids.contains(e.id) && e.isHeld ? e.handedOver(to, regNo, on) : e,
      ],
    );
  }

  bool isUnclaimed(Ticket t, DateTime now) =>
      t.status == TicketStatus.ready &&
      daysWaiting(t, now) >= settings.unclaimedAfterDays;

  bool matches(Ticket t, TicketFilter f, DateTime now) => switch (f) {
    TicketFilter.active => t.status.isOpen && t.status != TicketStatus.ready,
    TicketFilter.approval => t.status == TicketStatus.estimated,
    TicketFilter.ready =>
      t.status == TicketStatus.ready && !isUnclaimed(t, now),
    TicketFilter.unclaimed => isUnclaimed(t, now),
    TicketFilter.closed => !t.status.isOpen,
  };

  /// Tickets in a list, oldest waiting first for open lists (first in, first
  /// served), newest first for closed ones.
  List<Ticket> filtered(TicketFilter f, DateTime now, {String query = ''}) {
    final q = query.trim().toLowerCase();
    final qDigits = q.replaceAll(RegExp(r'\D'), '');
    final out = tickets.where((t) {
      if (q.isNotEmpty) {
        final i = t.intake;
        final hit =
            t.number.toLowerCase().contains(q) ||
            i.customerName.toLowerCase().contains(q) ||
            i.brandModel.toLowerCase().contains(q) ||
            i.serial.toLowerCase().contains(q) ||
            (qDigits.length >= 4 &&
                (i.imei.contains(qDigits) ||
                    i.customerPhone
                        .replaceAll(RegExp(r'\D'), '')
                        .contains(qDigits)));
        // A search looks across every list, so a returning customer is found
        // whatever state their old ticket is in.
        return hit;
      }
      return matches(t, f, now);
    }).toList();
    out.sort(
      (a, b) => f == TicketFilter.closed || q.isNotEmpty
          ? b.receivedAt.compareTo(a.receivedAt)
          : a.receivedAt.compareTo(b.receivedAt),
    );
    return out;
  }

  int count(TicketFilter f, DateTime now) =>
      tickets.where((t) => matches(t, f, now)).length;

  /// Passcodes the shop is holding right now. The fewer the better.
  int get secretsHeld => tickets.where((t) => t.lock.holdsSecret).length;

  /// Money owed on devices sitting ready on the shelf.
  int dueOnShelf() => tickets
      .where((t) => t.status == TicketStatus.ready && t.balanceDue > 0)
      .fold(0, (s, t) => s + t.balanceDue);

  /// A past repair of this device still under warranty, found by IMEI or
  /// serial — for when a customer comes back with "it broke again".
  Ticket? warrantyFor(String imeiOrSerial, DateTime now) {
    final key = normalizeImei(imeiOrSerial).toLowerCase();
    if (key.isEmpty) return null;
    for (final t in tickets.reversed) {
      final ends = t.warrantyEnds;
      if (ends == null) continue;
      final ids = {t.intake.imei.toLowerCase(), t.intake.serial.toLowerCase()};
      if (ids.contains(key) && !dateOnly(now).isAfter(ends)) return t;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'settings': settings.toJson(),
    'nextNumber': nextNumber,
    'tickets': [for (final t in tickets) t.toJson()],
    'ewaste': [for (final e in ewaste) e.toJson()],
  };

  /// Reads a stored book. Throws [FormatException] if it is not one.
  static RepairBook fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Not a repair book');
    try {
      final tickets = [
        for (final t in (json['tickets'] as List?) ?? const [])
          Ticket.fromJson(t as Map),
      ];
      return RepairBook(
        settings: ShopSettings.fromJson(json['settings']),
        tickets: tickets,
        ewaste: [
          for (final e in (json['ewaste'] as List?) ?? const [])
            EwasteItem.fromJson(e as Map),
        ],
        nextNumber: ((json['nextNumber'] as num?) ?? tickets.length + 1)
            .toInt(),
      );
    } on TypeError catch (e) {
      throw FormatException('Damaged repair book: $e');
    }
  }
}
