part of 'season.dart';

IconData _activityIcon(String activity) => activity == 'moto'
    ? Icons.two_wheeler_rounded
    : Icons.directions_bike_rounded;

class _SeasonDetail extends StatelessWidget {
  final IconData icon;
  final String text;
  const _SeasonDetail(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Icon(icon, size: 19, color: theme.colorScheme.secondary),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _GoalProgress extends StatelessWidget {
  final int progress, target;
  final bool preview;
  const _GoalProgress({
    required this.progress,
    required this.target,
    this.preview = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final value = (progress / target).clamp(0.0, 1.0);
    final done = value == 1;
    final label = preview ? 'Total prévu' : 'Découvertes du club';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              "${preview ? 'Total prévu · ' : ''}$progress sur $target",
              style: theme.textTheme.titleMedium,
            ),
            Text(
              done
                  ? (preview ? '100 %' : 'Objectif atteint')
                  : '${(value * 100).floor()} %',
              style: theme.textTheme.labelLarge?.copyWith(color: c.secondary),
            ),
          ],
        ),
        LinearProgressIndicator(
          semanticsLabel: '$label · $progress sur $target',
          backgroundColor: c.onPrimary.withValues(alpha: .12),
          color: c.secondary,
          minHeight: 8,
          borderRadius: BorderRadius.circular(9),
          value: value,
        ),
      ],
    );
  }
}

class _DiscoveryTarget extends StatefulWidget {
  final int initial;
  final ValueChanged<int?> onChanged;
  const _DiscoveryTarget({required this.initial, required this.onChanged});

  @override
  State<_DiscoveryTarget> createState() => _DiscoveryTargetState();
}

class _DiscoveryTargetState extends State<_DiscoveryTarget> {
  late final _controller = TextEditingController(
    text: widget.initial.toString(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update(String text) {
    widget.onChanged(int.tryParse(text));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final value = int.tryParse(_controller.text);
    Widget adjust(int delta) {
      final next = ((value ?? widget.initial) + delta).clamp(1, 500);
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: IconButton(
            tooltip: delta > 0
                ? 'Ajouter une découverte'
                : 'Retirer une découverte',
            icon: Icon(delta > 0 ? Icons.add_rounded : Icons.remove_rounded),
            style: IconButton.styleFrom(
              backgroundColor: c.secondaryContainer,
              foregroundColor: c.secondary,
            ),
            onPressed: value == next
                ? null
                : () {
                    final text = '$next';
                    _controller.value = TextEditingValue(
                      text: text,
                      selection: TextSelection.collapsed(offset: text.length),
                    );
                    _update(text);
                  },
          ),
        ),
      );
    }

    const label = 'Nombre de découvertes';
    final separate = MediaQuery.textScalerOf(context).scale(12) > 16;
    final field = TextFormField(
      controller: _controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      style: theme.textTheme.titleLarge?.copyWith(fontSize: 24),
      decoration: InputDecoration(
        labelText: separate ? null : label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        floatingLabelAlignment: FloatingLabelAlignment.center,
        prefixIcon: adjust(-1),
        suffixIcon: adjust(1),
      ),
      validator: (s) {
        final n = int.tryParse(s ?? '');
        return n == null || n < 1 || n > 500
            ? 'Choisissez un nombre de 1 à 500.'
            : null;
      },
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: _update,
    );
    if (!separate) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(label, style: theme.textTheme.labelLarge),
        Semantics(label: label, child: field),
      ],
    );
  }
}

/// A route over three ridges. All stops and shading use the active club ink.
class _ChallengeSummit extends CustomPainter {
  final ColorScheme c;
  const _ChallengeSummit(this.c);
  @override
  bool shouldRepaint(_ChallengeSummit old) => c != old.c;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 360, size.height / 147);
    const sky = Rect.fromLTWH(0, 0, 360, 147);
    Color shade(Color tint, double amount) =>
        Color.lerp(c.primaryContainer, tint, amount)!;
    final night = c.brightness == Brightness.dark;
    final snow = night ? shade(c.onPrimary, .72) : c.primaryContainer;
    final trees = night ? c.primary : shade(c.secondary, .73);
    final brush = Paint();
    canvas.drawRect(
      sky,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(.36, -.17),
          radius: 1.3,
          colors: [shade(c.copper, .52), shade(c.secondary, .25), c.primary],
        ).createShader(sky),
    );
    const sun = Offset(246, 65);
    for (final r in [68.0, 54.0, 42.0]) {
      canvas.drawCircle(sun, r, brush..color = c.copper.withValues(alpha: .11));
    }
    canvas.drawCircle(
      sun,
      32,
      brush..color = Color.lerp(c.copper, c.onPrimary, .22)!,
    );
    void ridge(Color color, List<Offset> points) {
      canvas.drawPath(Path()..addPolygon(points, true), brush..color = color);
    }

    for (final p in const [
      Offset(32, 32),
      Offset(66, 18),
      Offset(118, 44),
      Offset(168, 25),
      Offset(309, 35),
      Offset(343, 22),
    ]) {
      canvas.drawCircle(
        p,
        1,
        brush..color = c.onPrimary.withValues(alpha: .65),
      );
    }
    ridge(shade(c.secondary, .36), const [
      Offset(0, 72),
      Offset(47, 54),
      Offset(85, 68),
      Offset(128, 49),
      Offset(184, 82),
      Offset(219, 61),
      Offset(244, 80),
      Offset(307, 55),
      Offset(360, 69),
      Offset(360, 147),
      Offset(0, 147),
    ]);
    void peak(double x, double y, double h, double tint) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(h / 100);
      ridge(shade(c.secondary, tint), const [
        Offset(-156, 100),
        Offset(-57, 36),
        Offset(-36, 29),
        Offset(0, 0),
        Offset(39, 35),
        Offset(52, 36),
        Offset(138, 100),
      ]);
      ridge(shade(c.secondary, tint * .42), const [
        Offset(0, 0),
        Offset(39, 35),
        Offset(52, 36),
        Offset(138, 100),
        Offset(0, 100),
        Offset(-12, 59),
        Offset(7, 40),
      ]);
      ridge(snow, const [
        Offset(-46, 33),
        Offset(-36, 29),
        Offset(0, 0),
        Offset(28, 26),
        Offset(7, 14),
        Offset(1, 21),
        Offset(-6, 12),
        Offset(-26, 28),
        Offset(-23, 21),
      ]);
      canvas.restore();
    }

    peak(67, 36, 116, .42);
    peak(323, 46, 105, .32);
    peak(188, 54, 94, .48);
    ridge(shade(c.secondary, .11), const [
      Offset(0, 77),
      Offset(58, 99),
      Offset(114, 91),
      Offset(147, 98),
      Offset(183, 83),
      Offset(229, 72),
      Offset(277, 105),
      Offset(360, 74),
      Offset(360, 147),
      Offset(0, 147),
    ]);
    final path = Path()
      ..moveTo(56, 154)
      ..cubicTo(32, 117, 186, 128, 157, 110)
      ..cubicTo(113, 94, 259, 92, 229, 72);
    for (final (width, color) in [(7.0, c.primary), (3.0, c.secondary)]) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color,
      );
    }
    for (final stop in const [
      Offset(95, 128),
      Offset(157, 110),
      Offset(229, 72),
    ]) {
      canvas.drawCircle(stop, 5, brush..color = c.primary);
      canvas.drawCircle(stop, 3.2, brush..color = c.copper);
    }
    canvas.drawLine(
      const Offset(229, 71),
      const Offset(229, 31),
      Paint()
        ..strokeWidth = 2.5
        ..color = c.primary,
    );
    ridge(c.primary, const [Offset(229, 31), Offset(256, 39), Offset(229, 49)]);
    for (final (x, y, h) in const [
      (14.0, 117.0, 46.0),
      (35.0, 124.0, 33.0),
      (60.0, 135.0, 22.0),
      (292.0, 134.0, 32.0),
      (321.0, 126.0, 56.0),
      (347.0, 113.0, 37.0),
    ]) {
      for (final f in [0.0, .22, .45]) {
        final w = h * (.13 + f * .23);
        ridge(trees, [
          Offset(x - w, y + (f - .46) * h),
          Offset(x, y + (f - 1) * h),
          Offset(x + w, y + (f - .46) * h),
        ]);
      }
    }
    ridge(trees, const [
      Offset(0, 108),
      Offset(46, 125),
      Offset(80, 147),
      Offset(0, 147),
    ]);
    ridge(trees, const [
      Offset(152, 147),
      Offset(283, 126),
      Offset(360, 98),
      Offset(360, 147),
    ]);
  }
}
