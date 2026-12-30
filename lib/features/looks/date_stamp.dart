import 'package:flutter/material.dart';

enum DateStampFormat {
  yyMmDd, // '03 10 28
  isoDotted, // 2003.10.28
  mmDdYy, // 10 28 '03
  fullYear, // 2003 10 28
}

/// How the date gets onto the picture.
enum DateStampStyle {
  /// A digicam's own software writing blocky digits into the file: hard
  /// edges, one flat colour.
  digital,

  /// A film camera's date back: tiny lit segments shining through the film,
  /// so the digits glow and burn into whatever is behind them.
  dateBack,
}

enum DateStampPosition { bottomRight, bottomLeft, topRight }

enum DateStampColorStyle { orange, yellow, white }

extension DateStampColorStyleColor on DateStampColorStyle {
  Color get color => switch (this) {
    DateStampColorStyle.orange => const Color(0xFFFF6A1F),
    DateStampColorStyle.yellow => const Color(0xFFFFC21A),
    DateStampColorStyle.white => const Color(0xFFF5F5F5),
  };
}

@immutable
class DateStampSettings {
  const new({
    required this.enabled,
    this.format = DateStampFormat.yyMmDd,
    this.position = DateStampPosition.bottomRight,
    this.colorStyle = DateStampColorStyle.orange,
    this.yearOverride,
  });

  /// Persisted in a photo's `meta/<id>.json` sidecar (docs/ARCHITECTURE.md)
  /// so re-develop can reproduce the same stamp later.
  factory fromJson(Map<String, dynamic> json) => DateStampSettings(
    enabled: json['enabled'] as bool,
    format: DateStampFormat.values.byName(json['format'] as String),
    position: DateStampPosition.values.byName(json['position'] as String),
    colorStyle: DateStampColorStyle.values.byName(json['colorStyle'] as String),
    yearOverride: json['yearOverride'] as int?,
  );

  final bool enabled;
  final DateStampFormat format;
  final DateStampPosition position;
  final DateStampColorStyle colorStyle;

  /// When set, replaces the actual capture year in the rendered stamp
  /// (docs/LOOKS.md "custom date year" — an authenticity control users can
  /// set in Settings, not a way to falsify EXIF/metadata).
  final int? yearOverride;

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'format': format.name,
    'position': position.name,
    'colorStyle': colorStyle.name,
    if (yearOverride != null) 'yearOverride': yearOverride,
  };

  DateStampSettings copyWith({
    bool? enabled,
    DateStampFormat? format,
    DateStampPosition? position,
    DateStampColorStyle? colorStyle,
    int? yearOverride,
    bool clearYearOverride = false,
  }) {
    return DateStampSettings(
      enabled: enabled ?? this.enabled,
      format: format ?? this.format,
      position: position ?? this.position,
      colorStyle: colorStyle ?? this.colorStyle,
      yearOverride: clearYearOverride
          ? null
          : (yearOverride ?? this.yearOverride),
    );
  }
}

/// Formats `date` per `settings.format`, substituting
/// `settings.yearOverride` for the year when set. Pure logic, no
/// rendering — unit-tested in test/looks/date_stamp_test.dart.
String formatDateStamp(DateTime date, DateStampSettings settings) {
  final year = settings.yearOverride ?? date.year;
  final yy = (year % 100).toString().padLeft(2, '0');
  final yyyy = year.toString().padLeft(4, '0');
  final mm = date.month.toString().padLeft(2, '0');
  final dd = date.day.toString().padLeft(2, '0');

  return switch (settings.format) {
    DateStampFormat.yyMmDd => "'$yy $mm $dd",
    DateStampFormat.isoDotted => '$yyyy.$mm.$dd',
    DateStampFormat.mmDdYy => "$mm $dd '$yy",
    DateStampFormat.fullYear => '$yyyy $mm $dd',
  };
}

/// Paints the date stamp onto [canvas] inside [area], over the finished
/// picture so the look's colours don't touch it. The digits are drawn, not
/// set in a font: neither kind of real stamp ever looked like type.
void paintDateStamp(
  Canvas canvas,
  Rect area,
  DateTime date,
  DateStampSettings settings, {
  DateStampStyle style = DateStampStyle.dateBack,
}) {
  if (!settings.enabled) return;
  final text = formatDateStamp(date, settings);
  final short = area.shortestSide;
  final digital = style == DateStampStyle.digital;
  // Whole pixels, so the blocky digits keep perfectly hard edges.
  final unit = digital
      ? (short * 0.0040).roundToDouble().clamp(1.0, double.infinity)
      : short * 0.0032;
  final height = unit * (digital ? 8 : 9);
  final width = digital ? _pixelWidth(text) * unit : _segmentWidth(text) * unit;

  final marginX = area.width * (digital ? 0.055 : 0.06);
  final marginY = area.height * (digital ? 0.055 : 0.06);
  final left = settings.position == DateStampPosition.bottomLeft
      ? area.left + marginX
      : area.right - marginX - width;
  final top = settings.position == DateStampPosition.topRight
      ? area.top + marginY
      : area.bottom - marginY - height;

  if (digital) {
    _paintPixels(
      canvas,
      Offset(left.roundToDouble(), top.roundToDouble()),
      unit,
      text,
      settings.colorStyle.color,
    );
  } else {
    _paintSegments(
      canvas,
      Offset(left, top),
      unit,
      text,
      settings.colorStyle.color,
    );
  }
}

/// Blocky digits on a 4 x 8 grid, rows separated by bars.
const _pixels = <String, String>{
  '0': '.##.|#..#|#..#|#..#|#..#|#..#|#..#|.##.',
  '1': '.#..|##..|.#..|.#..|.#..|.#..|.#..|.#..',
  '2': '.##.|#..#|...#|...#|.##.|#...|#...|####',
  '3': '.##.|#..#|...#|.##.|...#|...#|#..#|.##.',
  '4': '#..#|#..#|#..#|#..#|####|...#|...#|...#',
  '5': '####|#...|#...|###.|...#|...#|#..#|.##.',
  '6': '.##.|#..#|#...|###.|#..#|#..#|#..#|.##.',
  '7': '####|...#|...#|..#.|..#.|..#.|.#..|.#..',
  '8': '.##.|#..#|#..#|.##.|#..#|#..#|#..#|.##.',
  '9': '.##.|#..#|#..#|#..#|.###|...#|#..#|.##.',
};

double _pixelAdvance(String c) => switch (c) {
  ' ' => 4,
  '.' || "'" => 2,
  _ => 5,
};

double _pixelWidth(String text) =>
    text.split('').fold<double>(0, (w, c) => w + _pixelAdvance(c)) - 1;

void _paintPixels(
  Canvas canvas,
  Offset origin,
  double unit,
  String text,
  Color color,
) {
  final paint = Paint()
    ..color = color
    ..isAntiAlias = false;
  var x = origin.dx;
  for (final c in text.split('')) {
    void block(num col, num row) => canvas.drawRect(
      Rect.fromLTWH(x + col * unit, origin.dy + row * unit, unit, unit),
      paint,
    );
    if (c == '.') {
      block(0, 7);
    } else if (c == "'") {
      block(0, 0);
      block(0, 1);
    } else {
      final rows = (_pixels[c] ?? '').split('|');
      for (var r = 0; r < rows.length; r++) {
        for (var k = 0; k < rows[r].length; k++) {
          if (rows[r][k] == '#') block(k, r);
        }
      }
    }
    x += _pixelAdvance(c) * unit;
  }
}

/// Which of the seven segments (a top, b/c right, d bottom, e/f left, g
/// middle) each digit lights.
const _segments = <String, String>{
  '0': 'abcdef',
  '1': 'bc',
  '2': 'abged',
  '3': 'abgcd',
  '4': 'fgbc',
  '5': 'afgcd',
  '6': 'afgedc',
  '7': 'abc',
  '8': 'abcdefg',
  '9': 'abcdfg',
};

double _segmentAdvance(String c) => switch (c) {
  ' ' => 5.2,
  '.' || "'" => 2.6,
  _ => 6.8,
};

double _segmentWidth(String text) =>
    text.split('').fold<double>(0, (w, c) => w + _segmentAdvance(c)) - 1.6;

void _paintSegments(
  Canvas canvas,
  Offset origin,
  double unit,
  String text,
  Color color,
) {
  final path = Path();
  // Segments stop short of each other, and the whole display leans.
  void line(double x1, double y1, double x2, double y2) {
    path
      ..moveTo(x1, y1)
      ..lineTo(x2, y2);
  }

  var x = 0.0;
  const w = 4.8;
  const h = 9.0;
  const gap = 0.75;
  for (final c in text.split('')) {
    if (c == '.') {
      line(x + 0.4, h, x + 0.6, h);
    } else if (c == "'") {
      line(x + 0.6, 0, x + 0.6, 1.9);
    }
    for (final s in (_segments[c] ?? '').split('')) {
      switch (s) {
        case 'a':
          line(x + gap, 0, x + w - gap, 0);
        case 'b':
          line(x + w, gap, x + w, h / 2 - gap);
        case 'c':
          line(x + w, h / 2 + gap, x + w, h - gap);
        case 'd':
          line(x + gap, h, x + w - gap, h);
        case 'e':
          line(x, h / 2 + gap, x, h - gap);
        case 'f':
          line(x, gap, x, h / 2 - gap);
        case 'g':
          line(x + gap, h / 2, x + w - gap, h / 2);
      }
    }
    x += _segmentAdvance(c);
  }

  Paint stroke(double width, Color c, double blur) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width
    ..color = c
    // Light adds to whatever is already on the film.
    ..blendMode = BlendMode.screen
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);

  final hot = Color.lerp(color, const Color(0xFFFFE9B0), 0.45)!;
  final red = Color.lerp(color, const Color(0xFFFF2A00), 0.55)!;
  canvas
    ..save()
    ..translate(origin.dx, origin.dy)
    ..scale(unit)
    ..skew(-0.12, 0)
    ..translate(1.1, 0)
    ..drawPath(path, stroke(2.6, red.withValues(alpha: 0.55), 1.3))
    ..drawPath(path, stroke(1.25, color, 0.35))
    ..drawPath(path, stroke(0.6, hot, 0.2))
    ..restore();
}
