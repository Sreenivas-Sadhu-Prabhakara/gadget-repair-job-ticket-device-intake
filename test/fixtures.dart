import 'package:repair_desk/domain/book.dart';
import 'package:repair_desk/domain/lock.dart';
import 'package:repair_desk/domain/ticket.dart';
import 'package:repair_desk/domain/workflow.dart';

/// A signature that is clearly not blank.
const List<List<(int, int)>> scribble = [
  [(100, 500), (200, 400), (300, 600), (400, 300), (500, 700)],
  [(600, 500), (700, 450), (800, 520), (900, 480)],
];

final DateTime day0 = DateTime(2026, 3, 10, 11, 30);

/// A valid IMEI (Luhn check digit 8).
const String goodImei = '490154203237518';

IntakeForm form({
  String name = 'Ramesh Kumar',
  String phone = '+91 98450 12345',
  DeviceKind kind = DeviceKind.phone,
  String model = 'Redmi Note 12',
  String imei = goodImei,
  String serial = '',
  String fault = 'Screen flickers, charging port loose',
  LockKind lock = LockKind.pin,
  String secret = '482915',
  int inspectionFee = 20000,
  bool ack = true,
  List<List<(int, int)>> signature = scribble,
  Set<ConditionFlag> condition = const {ConditionFlag.screenScratched},
}) => IntakeForm(
  intake: Intake(
    customerName: name,
    customerPhone: phone,
    kind: kind,
    brandModel: model,
    imei: imei,
    serial: serial,
    fault: fault,
    condition: condition,
    power: PowerState.powersOn,
    accessories: 'Charger, back case',
    inspectionFee: inspectionFee,
    dataBackupAcknowledged: ack,
  ),
  lockKind: lock,
  lockSecret: secret,
  signatureStrokes: signature,
);

/// A book with one freshly opened ticket.
(RepairBook, Ticket) openOne({IntakeForm? with_, RepairBook? book}) =>
    (book ?? RepairBook.empty).open(with_ ?? form(), 't1', day0);
