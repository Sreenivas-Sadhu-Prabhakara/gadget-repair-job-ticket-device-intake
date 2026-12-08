import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/lock.dart';
import '../domain/money.dart';

typedef Strokes = List<List<(int, int)>>;

/// A box the customer signs in with a finger. Strokes are kept in a 0..1000
/// square so the signature redraws the same on any screen.
class SignaturePad extends StatefulWidget {
  const SignaturePad({required this.onChanged, super.key});

  final ValueChanged<Strokes> onChanged;

  @override
  State<SignaturePad> createState() => _SignaturePadState();
}

class _SignaturePadState extends State<SignaturePad> {
  final Strokes _strokes = [];

  (int, int) _scale(Offset p, Size size) => (
    (p.dx / size.width * 1000).round().clamp(0, 1000),
    (p.dy / size.height * 1000).round().clamp(0, 1000),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Signature box. The customer signs here with a finger.',
          child: LayoutBuilder(
            builder: (context, box) {
              final size = Size(box.maxWidth, 160);
              return GestureDetector(
                key: const Key('signature-pad'),
                onPanStart: (d) => setState(
                  () => _strokes.add([_scale(d.localPosition, size)]),
                ),
                onPanUpdate: (d) => setState(
                  () => _strokes.last.add(_scale(d.localPosition, size)),
                ),
                onPanEnd: (_) =>
                    widget.onChanged([for (final s in _strokes) List.of(s)]),
                child: Container(
                  height: size.height,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: CustomPaint(
                    painter: SignaturePainter(_strokes, scheme.onSurface),
                  ),
                ),
              );
            },
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              setState(_strokes.clear);
              widget.onChanged(const []);
            },
            child: const Text('Clear signature'),
          ),
        ),
      ],
    );
  }
}

class SignaturePainter extends CustomPainter {
  SignaturePainter(this.strokes, this.colour);

  final Strokes strokes;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = colour
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    Offset at((int, int) p) =>
        Offset(p.$1 / 1000 * size.width, p.$2 / 1000 * size.height);
    for (final s in strokes) {
      if (s.isEmpty) continue;
      final path = Path()..moveTo(at(s.first).dx, at(s.first).dy);
      for (final p in s.skip(1)) {
        path.lineTo(at(p).dx, at(p).dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(SignaturePainter old) => true;
}

/// A stored signature, drawn read-only.
class SignatureView extends StatelessWidget {
  const SignatureView({required this.strokes, super.key});

  final Strokes strokes;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 90,
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: CustomPaint(
        painter: SignaturePainter(strokes, scheme.onSurface),
        size: Size.infinite,
      ),
    );
  }
}

/// The 3 x 3 unlock-pattern grid. The customer shows the pattern; the counter
/// taps the dots in the same order. Dots a straight line would cross are
/// added the way the phone adds them.
class PatternPad extends StatefulWidget {
  const PatternPad({required this.onChanged, super.key});

  final ValueChanged<String> onChanged;

  @override
  State<PatternPad> createState() => _PatternPadState();
}

class _PatternPadState extends State<PatternPad> {
  List<int> _dots = [];

  void _tap(int dot) {
    setState(() => _dots = normalizePattern([..._dots, dot]));
    widget.onChanged(formatPattern(_dots));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        SizedBox(
          width: 228,
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            children: [
              for (var d = 1; d <= 9; d++)
                Semantics(
                  button: true,
                  label: 'Dot $d',
                  child: InkWell(
                    key: Key('dot-$d'),
                    customBorder: const CircleBorder(),
                    onTap: () => _tap(d),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _dots.contains(d)
                            ? scheme.primary
                            : scheme.surfaceContainerHighest,
                      ),
                      child: Text(
                        _dots.contains(d) ? '${_dots.indexOf(d) + 1}' : '',
                        style: TextStyle(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _dots.isEmpty
              ? 'Tap the dots in the order the customer draws them'
              : 'Pattern: ${formatPattern(_dots)}',
        ),
        TextButton(
          onPressed: () {
            setState(() => _dots = []);
            widget.onChanged('');
          },
          child: const Text('Clear pattern'),
        ),
      ],
    );
  }
}

/// Shows a message for the customer and hands it to the phone's share sheet
/// (WhatsApp, SMS, print). The app never sends anything itself. Returns true
/// if the message was shared or copied.
Future<bool> showMessageSheet(
  BuildContext context, {
  required String title,
  required String text,
}) async {
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheet).height * 0.5,
              ),
              child: SingleChildScrollView(child: SelectableText(text)),
            ),
            const SizedBox(height: 8),
            Text(
              'This app will not send anything. Share it to WhatsApp, SMS or a '
              'printer and send it yourself.',
              style: Theme.of(sheet).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: text));
                      if (sheet.mounted) Navigator.pop(sheet, true);
                    },
                    child: const Text('Copy'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      try {
                        await SharePlus.instance.share(
                          ShareParams(text: text, subject: title),
                        );
                      } on Exception {
                        await Clipboard.setData(ClipboardData(text: text));
                      }
                      if (sheet.mounted) Navigator.pop(sheet, true);
                    },
                    child: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return sent ?? false;
}

/// Asks for an amount and (optionally) a line of text. Returns null if
/// cancelled.
Future<(int, String)?> askAmount(
  BuildContext context, {
  required String title,
  required String amountLabel,
  required Currency currency,
  String? textLabel,
  int? initial,
  String? help,
}) {
  final amount = TextEditingController(
    text: initial == null || initial == 0 ? '' : plainAmount(initial),
  );
  final text = TextEditingController();
  String? error;
  return showDialog<(int, String)>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (dialog, setState) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (help != null) ...[Text(help), const SizedBox(height: 12)],
              TextField(
                controller: amount,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: amountLabel,
                  prefixText: '${currency.symbol} ',
                  errorText: error,
                ),
              ),
              if (textLabel != null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: text,
                  maxLines: 2,
                  decoration: InputDecoration(labelText: textLabel),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = parseAmount(amount.text);
              if (v == null) {
                setState(() => error = 'Write it like 1500 or 1500.50');
                return;
              }
              Navigator.pop(dialog, (v, text.text));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

/// Shows the result of a workflow step: the error, if any.
void showOutcome(BuildContext context, String? error, {String? done}) {
  final text = error ?? done;
  if (text == null || !context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error == null
            ? null
            : Theme.of(context).colorScheme.error,
      ),
    );
}
