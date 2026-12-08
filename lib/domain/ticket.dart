/// One repair job: what came in over the counter, in what state, what was
/// agreed, and everything that happened to it until it went back out.
///
/// The intake half (device, condition, accessories, fault, lock, signature)
/// is frozen once signed — later facts are added as events, never by editing
/// what the customer signed.
library;

import 'lock.dart';

enum DeviceKind {
  phone('Phone'),
  tablet('Tablet'),
  laptop('Laptop'),
  other('Other');

  const DeviceKind(this.label);

  final String label;

  /// Phones and tablets with a SIM carry an IMEI.
  bool get hasImei => this == phone || this == tablet;

  static DeviceKind fromName(String? n) =>
      DeviceKind.values.firstWhere((k) => k.name == n, orElse: () => other);
}

/// The marks on a device that customers most often dispute at pickup.
enum ConditionFlag {
  screenCracked('Screen cracked'),
  screenScratched('Screen scratched'),
  backCracked('Back glass / cover cracked'),
  bodyScratches('Body scratches'),
  dents('Dents or bent frame'),
  cameraLens('Camera lens damaged'),
  buttonsMissing('Buttons missing or stuck'),
  waterDamage('Signs of liquid damage'),
  batterySwollen('Battery swollen'),
  screwsMissing('Screws missing / opened before');

  const ConditionFlag(this.label);

  final String label;
}

enum PowerState {
  powersOn('Powers on'),
  deadOnArrival('Does not power on'),
  notTested('Not tested at counter');

  const PowerState(this.label);

  final String label;
}

enum TicketStatus {
  received('Received'),
  estimated('Awaiting approval'),
  approved('Approved'),
  awaitingParts('Waiting for parts'),
  inRepair('In repair'),
  ready('Ready for pickup'),
  delivered('Delivered'),
  disposed('Disposed (unclaimed)');

  const TicketStatus(this.label);

  final String label;

  bool get isOpen => this != delivered && this != disposed;

  static TicketStatus fromName(String? n) => TicketStatus.values.firstWhere(
    (s) => s.name == n,
    orElse: () => received,
  );
}

/// How the customer said yes (or no) to an estimate.
enum ApprovalChannel {
  inPerson('In person'),
  phoneCall('Phone call'),
  whatsapp('WhatsApp'),
  sms('SMS');

  const ApprovalChannel(this.label);

  final String label;

  static ApprovalChannel fromName(String? n) => ApprovalChannel.values
      .firstWhere((c) => c.name == n, orElse: () => inPerson);
}

/// A customer's hand-drawn signature, as strokes in a 0..1000 box so it scales
/// to any screen and stays small in storage.
class Signature {
  const Signature({required this.strokes, required this.signedAt});

  final List<List<(int, int)>> strokes;
  final DateTime signedAt;

  /// A dot or an accidental tap is not a signature.
  static bool isBlank(List<List<(int, int)>> strokes) =>
      strokes.where((s) => s.length >= 2).fold<int>(0, (n, s) => n + s.length) <
      8;

  Map<String, Object?> toJson() => {
    'at': signedAt.toIso8601String(),
    'strokes': [
      for (final s in strokes)
        [
          for (final (x, y) in s) ...[x, y],
        ],
    ],
  };

  static Signature? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse((json['at'] as String?) ?? '');
    if (at == null) return null;
    final strokes = <List<(int, int)>>[];
    for (final raw in (json['strokes'] as List?) ?? const []) {
      final flat = (raw as List).cast<num>();
      strokes.add([
        for (var i = 0; i + 1 < flat.length; i += 2)
          (flat[i].toInt(), flat[i + 1].toInt()),
      ]);
    }
    return Signature(strokes: strokes, signedAt: at);
  }
}

class Payment {
  const Payment({required this.at, required this.amount, this.note = ''});

  final DateTime at;
  final int amount;
  final String note;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'amount': amount,
    if (note.isNotEmpty) 'note': note,
  };

  static Payment fromJson(Map json) => Payment(
    at: DateTime.parse(json['at'] as String),
    amount: (json['amount'] as num).toInt(),
    note: (json['note'] as String?) ?? '',
  );
}

/// One line of the ticket's history. Append-only.
class TicketEvent {
  const TicketEvent({required this.at, required this.text, this.status});

  final DateTime at;
  final String text;

  /// The status the ticket moved to, when this event was a move.
  final TicketStatus? status;

  Map<String, Object?> toJson() => {
    'at': at.toIso8601String(),
    'text': text,
    if (status != null) 'status': status!.name,
  };

  static TicketEvent fromJson(Map json) => TicketEvent(
    at: DateTime.parse(json['at'] as String),
    text: json['text'] as String,
    status: json['status'] == null
        ? null
        : TicketStatus.fromName(json['status'] as String),
  );
}

/// What came over the counter. Frozen once the customer signs.
class Intake {
  const Intake({
    required this.customerName,
    required this.customerPhone,
    required this.kind,
    required this.brandModel,
    required this.fault,
    this.imei = '',
    this.serial = '',
    this.colour = '',
    this.condition = const {},
    this.power = PowerState.notTested,
    this.conditionNotes = '',
    this.accessories = '',
    this.photoPaths = const [],
    this.inspectionFee = 0,
    this.dataBackupAcknowledged = false,
  });

  final String customerName;
  final String customerPhone;
  final DeviceKind kind;
  final String brandModel;
  final String imei;
  final String serial;
  final String colour;
  final String fault;
  final Set<ConditionFlag> condition;
  final PowerState power;
  final String conditionNotes;

  /// What else came in with the device: charger, case, SIM, memory card.
  final String accessories;

  /// Condition photos, as files in the app's own folder on this phone.
  final List<String> photoPaths;

  /// What the customer agreed to pay if the device comes back unrepaired.
  final int inspectionFee;

  /// The customer was told data may be lost and to back up first.
  final bool dataBackupAcknowledged;

  Intake withPhotos(List<String> paths) => Intake(
    customerName: customerName,
    customerPhone: customerPhone,
    kind: kind,
    brandModel: brandModel,
    fault: fault,
    imei: imei,
    serial: serial,
    colour: colour,
    condition: condition,
    power: power,
    conditionNotes: conditionNotes,
    accessories: accessories,
    photoPaths: paths,
    inspectionFee: inspectionFee,
    dataBackupAcknowledged: dataBackupAcknowledged,
  );

  /// The device in a few words: `Phone · Redmi Note 12 · IMEI 4901…7518`.
  String get deviceLine {
    final id = imei.isNotEmpty
        ? 'IMEI $imei'
        : serial.isNotEmpty
        ? 'S/N $serial'
        : '';
    return [kind.label, brandModel, if (id.isNotEmpty) id].join(' · ');
  }

  Map<String, Object?> toJson() => {
    'customerName': customerName,
    'customerPhone': customerPhone,
    'kind': kind.name,
    'brandModel': brandModel,
    'imei': imei,
    'serial': serial,
    'colour': colour,
    'fault': fault,
    'condition': [for (final c in condition) c.name],
    'power': power.name,
    'conditionNotes': conditionNotes,
    'accessories': accessories,
    'photos': photoPaths,
    'inspectionFee': inspectionFee,
    'dataBackupAcknowledged': dataBackupAcknowledged,
  };

  static Intake fromJson(Map json) => Intake(
    customerName: json['customerName'] as String,
    customerPhone: (json['customerPhone'] as String?) ?? '',
    kind: DeviceKind.fromName(json['kind'] as String?),
    brandModel: (json['brandModel'] as String?) ?? '',
    imei: (json['imei'] as String?) ?? '',
    serial: (json['serial'] as String?) ?? '',
    colour: (json['colour'] as String?) ?? '',
    fault: (json['fault'] as String?) ?? '',
    condition: {
      for (final n in (json['condition'] as List?) ?? const [])
        ...ConditionFlag.values.where((c) => c.name == n),
    },
    power: PowerState.values.firstWhere(
      (p) => p.name == json['power'],
      orElse: () => PowerState.notTested,
    ),
    conditionNotes: (json['conditionNotes'] as String?) ?? '',
    accessories: (json['accessories'] as String?) ?? '',
    photoPaths: ((json['photos'] as List?) ?? const []).cast<String>(),
    inspectionFee: ((json['inspectionFee'] as num?) ?? 0).toInt(),
    dataBackupAcknowledged: json['dataBackupAcknowledged'] == true,
  );
}

class Ticket {
  const Ticket({
    required this.id,
    required this.number,
    required this.receivedAt,
    required this.intake,
    required this.lock,
    required this.intakeSignature,
    this.status = TicketStatus.received,
    this.diagnosis = '',
    this.estimate,
    this.approvedAmount,
    this.approvedVia,
    this.declined = false,
    this.partsNote = '',
    this.finalCharge,
    this.repaired,
    this.readyAt,
    this.pickupNotices = 0,
    this.warrantyDays = 0,
    this.closedAt,
    this.pickupSignature,
    this.payments = const [],
    this.events = const [],
  });

  final String id;

  /// What the customer quotes at pickup: `JT-0042`.
  final String number;
  final DateTime receivedAt;
  final Intake intake;
  final DeviceLock lock;
  final Signature intakeSignature;

  final TicketStatus status;
  final String diagnosis;

  /// The current estimate, once given.
  final int? estimate;

  /// The amount the customer said yes to. The final charge may not exceed it.
  final int? approvedAmount;
  final ApprovalChannel? approvedVia;
  final bool declined;
  final String partsNote;

  /// What the customer owes in total, fixed when the device is marked ready.
  final int? finalCharge;

  /// Whether the fault was fixed. Null until the device is ready.
  final bool? repaired;
  final DateTime? readyAt;

  /// How many times the customer has been told the device is waiting.
  final int pickupNotices;

  /// Repair warranty in days from pickup, fixed when the device is ready.
  final int warrantyDays;

  /// Delivered or disposed.
  final DateTime? closedAt;
  final Signature? pickupSignature;
  final List<Payment> payments;
  final List<TicketEvent> events;

  int get paid => payments.fold(0, (sum, p) => sum + p.amount);

  /// What is still owed: the final charge if fixed, otherwise the current
  /// estimate (or inspection fee) as a guide.
  int get balanceDue {
    final charge = finalCharge ?? estimate ?? intake.inspectionFee;
    return charge - paid;
  }

  /// Last day the repair warranty covers, once delivered.
  DateTime? get warrantyEnds {
    if (status != TicketStatus.delivered || closedAt == null) return null;
    if (repaired != true || warrantyDays <= 0) return null;
    final d = closedAt!;
    return DateTime.utc(d.year, d.month, d.day + warrantyDays);
  }

  Ticket copyWith({
    Intake? intake,
    DeviceLock? lock,
    TicketStatus? status,
    String? diagnosis,
    int? estimate,
    int? Function()? approvedAmount,
    ApprovalChannel? Function()? approvedVia,
    bool? declined,
    String? partsNote,
    int? finalCharge,
    bool? repaired,
    DateTime? readyAt,
    int? pickupNotices,
    int? warrantyDays,
    DateTime? closedAt,
    Signature? pickupSignature,
    List<Payment>? payments,
    List<TicketEvent>? events,
  }) => Ticket(
    id: id,
    number: number,
    receivedAt: receivedAt,
    intake: intake ?? this.intake,
    lock: lock ?? this.lock,
    intakeSignature: intakeSignature,
    status: status ?? this.status,
    diagnosis: diagnosis ?? this.diagnosis,
    estimate: estimate ?? this.estimate,
    approvedAmount: approvedAmount == null
        ? this.approvedAmount
        : approvedAmount(),
    approvedVia: approvedVia == null ? this.approvedVia : approvedVia(),
    declined: declined ?? this.declined,
    partsNote: partsNote ?? this.partsNote,
    finalCharge: finalCharge ?? this.finalCharge,
    repaired: repaired ?? this.repaired,
    readyAt: readyAt ?? this.readyAt,
    pickupNotices: pickupNotices ?? this.pickupNotices,
    warrantyDays: warrantyDays ?? this.warrantyDays,
    closedAt: closedAt ?? this.closedAt,
    pickupSignature: pickupSignature ?? this.pickupSignature,
    payments: payments ?? this.payments,
    events: events ?? this.events,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'number': number,
    'receivedAt': receivedAt.toIso8601String(),
    'intake': intake.toJson(),
    'lock': lock.toJson(),
    'intakeSignature': intakeSignature.toJson(),
    'status': status.name,
    'diagnosis': diagnosis,
    'estimate': ?estimate,
    'approvedAmount': ?approvedAmount,
    'approvedVia': ?approvedVia?.name,
    'declined': declined,
    'partsNote': partsNote,
    'finalCharge': ?finalCharge,
    'repaired': ?repaired,
    'readyAt': ?readyAt?.toIso8601String(),
    'pickupNotices': pickupNotices,
    'warrantyDays': warrantyDays,
    'closedAt': ?closedAt?.toIso8601String(),
    'pickupSignature': ?pickupSignature?.toJson(),
    'payments': [for (final p in payments) p.toJson()],
    'events': [for (final e in events) e.toJson()],
  };

  static Ticket fromJson(Map json) {
    DateTime? date(String key) =>
        DateTime.tryParse((json[key] as String?) ?? '');
    int? amount(String key) => (json[key] as num?)?.toInt();
    return Ticket(
      id: json['id'] as String,
      number: json['number'] as String,
      receivedAt: DateTime.parse(json['receivedAt'] as String),
      intake: Intake.fromJson(json['intake'] as Map),
      lock: DeviceLock.fromJson(json['lock']),
      intakeSignature:
          Signature.fromJson(json['intakeSignature']) ??
          Signature(strokes: const [], signedAt: DateTime(1970)),
      status: TicketStatus.fromName(json['status'] as String?),
      diagnosis: (json['diagnosis'] as String?) ?? '',
      estimate: amount('estimate'),
      approvedAmount: amount('approvedAmount'),
      approvedVia: json['approvedVia'] == null
          ? null
          : ApprovalChannel.fromName(json['approvedVia'] as String),
      declined: json['declined'] == true,
      partsNote: (json['partsNote'] as String?) ?? '',
      finalCharge: amount('finalCharge'),
      repaired: json['repaired'] as bool?,
      readyAt: date('readyAt'),
      pickupNotices: amount('pickupNotices') ?? 0,
      warrantyDays: amount('warrantyDays') ?? 0,
      closedAt: date('closedAt'),
      pickupSignature: Signature.fromJson(json['pickupSignature']),
      payments: [
        for (final p in (json['payments'] as List?) ?? const [])
          Payment.fromJson(p as Map),
      ],
      events: [
        for (final e in (json['events'] as List?) ?? const [])
          TicketEvent.fromJson(e as Map),
      ],
    );
  }
}
