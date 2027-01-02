import 'dart:convert';
import '../utils/calculations.dart';

/// Én humletilsetning. I whirlpool brukes ikke [minutes].
class Hop {
  final String name;
  final double grams;
  final double aa;
  final int minutes; // minutter igjen av koket

  const Hop({
    required this.name,
    required this.grams,
    required this.aa,
    required this.minutes,
  });

  /// «Citra 30 g», til timer og varsler.
  String get label => '$name ${formatNumber(grams)} g';

  Map<String, dynamic> toJson() =>
      {'name': name, 'grams': grams, 'aa': aa, 'minutes': minutes};

  factory Hop.fromJson(Map<String, dynamic> j) => Hop(
        name: j['name'] as String,
        grams: (j['grams'] as num).toDouble(),
        aa: (j['aa'] as num).toDouble(),
        minutes: j['minutes'] as int,
      );
}

/// Én måling under gjæringen. SG er ferdig korrigert.
class Reading {
  final String id;
  final DateTime at;
  final double sg;
  final double? tempC;
  final String note;

  const Reading({
    required this.id,
    required this.at,
    required this.sg,
    this.tempC,
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at.toIso8601String(),
        'sg': sg,
        if (tempC != null) 'tempC': tempC,
        if (note.isNotEmpty) 'note': note,
      };

  factory Reading.fromJson(Map<String, dynamic> j) => Reading(
        id: j['id'] as String,
        at: DateTime.parse(j['at'] as String),
        sg: (j['sg'] as num).toDouble(),
        tempC: (j['tempC'] as num?)?.toDouble(),
        note: j['note'] as String? ?? '',
      );
}

enum BatchPhase { planned, fermenting, done }

enum FermentState {
  /// For få målinger til å si noe.
  unknown,

  /// SG synker fortsatt, eller har ikke stått stille lenge nok.
  active,

  /// SG står stille, og ølet er gjæret godt ut.
  finished,

  /// SG står stille, men mye sukker er igjen.
  stalled,
}

/// Et brygg, fra plan til ferdig øl. Verdiene fra kalkulatorene er null til de
/// er lagret i brygget.
class Batch {
  final String id;
  final int number;
  final String name;
  final DateTime date; // da brygget ble opprettet
  final double og;
  final double? fg;
  final double? abv;
  final String notes;
  final String style;
  final String yeastStrain;

  final double? volumeL;
  final DateTime? brewedAt;

  // Vann
  final double? maltKg;
  final double? mashRatio;
  final double? evapL;
  final double? absorptionPerKg;
  final double? trubL;
  final String? waterStyle;

  // Humle
  final List<Hop> hops;
  final bool useWhirlpool;
  final double? whirlpoolTempC;
  final double? whirlpoolMinutes;
  final List<Hop> whirlpoolHops;

  // Gjær og karbonering
  final String? yeastType;
  final double? co2Volumes;
  final double? kegTempC;
  final int? kegDays;
  final double? fermentTempC;

  /// Målinger i tidsrekkefølge.
  final List<Reading> readings;

  const Batch({
    required this.id,
    required this.number,
    required this.name,
    required this.date,
    required this.og,
    this.fg,
    this.abv,
    this.notes = '',
    this.style = '',
    this.yeastStrain = '',
    this.volumeL,
    this.brewedAt,
    this.maltKg,
    this.mashRatio,
    this.evapL,
    this.absorptionPerKg,
    this.trubL,
    this.waterStyle,
    this.hops = const [],
    this.useWhirlpool = false,
    this.whirlpoolTempC,
    this.whirlpoolMinutes,
    this.whirlpoolHops = const [],
    this.yeastType,
    this.co2Volumes,
    this.kegTempC,
    this.kegDays,
    this.fermentTempC,
    this.readings = const [],
  });

  // ── Avledet ────────────────────────────────────────────────────────────────

  BatchPhase get phase => fg != null
      ? BatchPhase.done
      : brewedAt != null || readings.isNotEmpty
          ? BatchPhase.fermenting
          : BatchPhase.planned;

  /// Vann som trengs i alt, eller null hvis maltmengden ikke er lagret.
  ({double mash, double sparge})? get water {
    final malt = maltKg, volume = volumeL;
    if (malt == null || volume == null) return null;
    final ratio = mashRatio ?? 2.5;
    return (
      mash: mashWater(malt, ratio: ratio),
      sparge: spargeWater(volume, malt,
          ratio: ratio,
          absorptionPerKg: absorptionPerKg ?? 0.8,
          evaporationLiters: evapL ?? 3.0,
          trubLoss: trubL ?? 1.5),
    );
  }

  /// Samlet IBU, eller null uten lagret humle.
  double? get ibu {
    final volume = volumeL;
    if (volume == null || (hops.isEmpty && whirlpoolHops.isEmpty)) return null;
    final boilSG = averageBoilSG(
        ogSG: og, postBoilLiters: volume, evaporationLiters: evapL ?? 3.0);
    var sum = 0.0;
    for (final h in hops) {
      sum += ibuContribution(
          grams: h.grams,
          aa: h.aa,
          timeMins: h.minutes.toDouble(),
          wortSG: boilSG,
          volumeLiters: volume);
    }
    if (useWhirlpool) {
      for (final h in whirlpoolHops) {
        sum += whirlpoolIbu(
            grams: h.grams,
            aa: h.aa,
            wortSG: og,
            volumeLiters: volume,
            tempC: whirlpoolTempC ?? 85,
            standMinutes: whirlpoolMinutes ?? 20);
      }
    }
    return sum;
  }

  /// SG regnes som uendret innenfor ±0,001 i minst to døgn.
  FermentState get fermentState => _ferment.state;

  /// Hvor lenge SG har stått stille fram til siste måling.
  Duration get stableFor => _ferment.stable;

  ({FermentState state, Duration stable}) get _ferment {
    if (readings.length < 2) {
      return (state: FermentState.unknown, stable: Duration.zero);
    }
    final last = readings.last;
    var since = last.at;
    for (final r in readings.reversed) {
      // Litt slingring, så 1,010 og 1,011 regnes som likt tross avrunding
      if ((r.sg - last.sg).abs() > 0.00105) break;
      since = r.at;
    }
    final stable = last.at.difference(since);
    if (stable < const Duration(hours: 48)) {
      return (state: FermentState.active, stable: stable);
    }
    return (
      state: og > last.sg && apparentAttenuation(og, last.sg) >= 60
          ? FermentState.finished
          : FermentState.stalled,
      stable: stable
    );
  }

  // ── Endring ────────────────────────────────────────────────────────────────

  /// Versjon 1.0.0 lagret feil OG når refraktometer var i bruk (f.eks. -0,139),
  /// mens FG og ABV ble riktige. Da kan OG regnes tilbake fra ABV-formelen.
  Batch repaired() {
    if (og >= 0.98 && og <= 1.3) return this;
    final abv = this.abv, fg = this.fg;
    if (abv == null || fg == null || abv <= 0 || fg <= 0) return this;
    final k = abv * 0.794 / (76.08 * fg);
    return Batch.fromJson({...toJson(), 'og': (fg + 1.775 * k) / (1 + k)});
  }

  /// Setter OG og FG og regner ut ABV på nytt. FG null betyr ikke ferdig.
  Batch withGravity({required double og, required double? fg}) =>
      Batch.fromJson({
        ...toJson(),
        'og': og,
        'fg': fg,
        'abv': fg == null || og <= fg ? null : calculateABV(og, fg),
      });

  Batch withReadings(List<Reading> list) =>
      copyWith(readings: [...list]..sort((a, b) => a.at.compareTo(b.at)));

  Batch copyWith({
    String? name,
    String? notes,
    String? style,
    String? yeastStrain,
    double? og,
    double? volumeL,
    DateTime? brewedAt,
    double? maltKg,
    double? mashRatio,
    double? evapL,
    double? absorptionPerKg,
    double? trubL,
    String? waterStyle,
    List<Hop>? hops,
    bool? useWhirlpool,
    double? whirlpoolTempC,
    double? whirlpoolMinutes,
    List<Hop>? whirlpoolHops,
    String? yeastType,
    double? co2Volumes,
    double? kegTempC,
    int? kegDays,
    double? fermentTempC,
    List<Reading>? readings,
  }) {
    final next = Batch(
      id: id,
      number: number,
      name: name ?? this.name,
      date: date,
      og: this.og,
      fg: fg,
      abv: abv,
      notes: notes ?? this.notes,
      style: style ?? this.style,
      yeastStrain: yeastStrain ?? this.yeastStrain,
      volumeL: volumeL ?? this.volumeL,
      brewedAt: brewedAt ?? this.brewedAt,
      maltKg: maltKg ?? this.maltKg,
      mashRatio: mashRatio ?? this.mashRatio,
      evapL: evapL ?? this.evapL,
      absorptionPerKg: absorptionPerKg ?? this.absorptionPerKg,
      trubL: trubL ?? this.trubL,
      waterStyle: waterStyle ?? this.waterStyle,
      hops: hops ?? this.hops,
      useWhirlpool: useWhirlpool ?? this.useWhirlpool,
      whirlpoolTempC: whirlpoolTempC ?? this.whirlpoolTempC,
      whirlpoolMinutes: whirlpoolMinutes ?? this.whirlpoolMinutes,
      whirlpoolHops: whirlpoolHops ?? this.whirlpoolHops,
      yeastType: yeastType ?? this.yeastType,
      co2Volumes: co2Volumes ?? this.co2Volumes,
      kegTempC: kegTempC ?? this.kegTempC,
      kegDays: kegDays ?? this.kegDays,
      fermentTempC: fermentTempC ?? this.fermentTempC,
      readings: readings ?? this.readings,
    );
    return og == null || og == this.og
        ? next
        : next.withGravity(og: og, fg: fg);
  }

  // ── Lagring ────────────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() {
    final all = <String, dynamic>{
      'id': id,
      'number': number,
      'name': name,
      'date': date.toIso8601String(),
      'og': og,
      'fg': fg,
      'abv': abv,
      'notes': notes,
      'style': style,
      'yeastStrain': yeastStrain,
      'volumeL': volumeL,
      'brewedAt': brewedAt?.toIso8601String(),
      'maltKg': maltKg,
      'mashRatio': mashRatio,
      'evapL': evapL,
      'absorptionPerKg': absorptionPerKg,
      'trubL': trubL,
      'waterStyle': waterStyle,
      'hops': hops.isEmpty ? null : [for (final h in hops) h.toJson()],
      'useWhirlpool': useWhirlpool ? true : null,
      'whirlpoolTempC': whirlpoolTempC,
      'whirlpoolMinutes': whirlpoolMinutes,
      'whirlpoolHops': whirlpoolHops.isEmpty
          ? null
          : [for (final h in whirlpoolHops) h.toJson()],
      'yeastType': yeastType,
      'co2Volumes': co2Volumes,
      'kegTempC': kegTempC,
      'kegDays': kegDays,
      'fermentTempC': fermentTempC,
      'readings':
          readings.isEmpty ? null : [for (final r in readings) r.toJson()],
    };
    return all..removeWhere((_, v) => v == null);
  }

  factory Batch.fromJson(Map<String, dynamic> json) {
    double? d(String k) => (json[k] as num?)?.toDouble();
    List<T> list<T>(String k, T Function(Map<String, dynamic>) read) => [
          for (final e in json[k] as List? ?? const [])
            read(e as Map<String, dynamic>)
        ];
    final brewedAt = json['brewedAt'] as String?;
    return Batch(
      id: json['id'] as String,
      number: json['number'] as int,
      name: json['name'] as String,
      date: DateTime.parse(json['date'] as String),
      og: (json['og'] as num).toDouble(),
      fg: d('fg'),
      abv: d('abv'),
      notes: json['notes'] as String? ?? '',
      style: json['style'] as String? ?? '',
      yeastStrain: json['yeastStrain'] as String? ?? '',
      volumeL: d('volumeL'),
      brewedAt: brewedAt == null ? null : DateTime.parse(brewedAt),
      maltKg: d('maltKg'),
      mashRatio: d('mashRatio'),
      evapL: d('evapL'),
      absorptionPerKg: d('absorptionPerKg'),
      trubL: d('trubL'),
      waterStyle: json['waterStyle'] as String?,
      hops: list('hops', Hop.fromJson),
      useWhirlpool: json['useWhirlpool'] as bool? ?? false,
      whirlpoolTempC: d('whirlpoolTempC'),
      whirlpoolMinutes: d('whirlpoolMinutes'),
      whirlpoolHops: list('whirlpoolHops', Hop.fromJson),
      yeastType: json['yeastType'] as String?,
      co2Volumes: d('co2Volumes'),
      kegTempC: d('kegTempC'),
      kegDays: json['kegDays'] as int?,
      fermentTempC: d('fermentTempC'),
      readings: list('readings', Reading.fromJson)
        ..sort((a, b) => a.at.compareTo(b.at)),
    );
  }

  /// Leser alle batcher som lar seg lese. [damaged] er true hvis noe ikke gjorde
  /// det, slik at én ødelagt oppføring ikke tar med seg resten av loggen.
  static ({List<Batch> batches, bool damaged}) listFromJson(String jsonStr) {
    try {
      return readList(jsonDecode(jsonStr) as List);
    } catch (_) {
      return (batches: <Batch>[], damaged: true);
    }
  }

  static ({List<Batch> batches, bool damaged}) readList(List source) {
    final batches = <Batch>[];
    var damaged = false;
    for (final e in source) {
      try {
        batches.add(Batch.fromJson(e as Map<String, dynamic>).repaired());
      } catch (_) {
        damaged = true;
      }
    }
    return (batches: batches, damaged: damaged);
  }

  static String listToJson(List<Batch> batches) {
    return jsonEncode(batches.map((b) => b.toJson()).toList());
  }
}

/// 30.0 blir «30», 12.5 blir «12,5».
String formatNumber(double v) => v == v.roundToDouble()
    ? v.toStringAsFixed(0)
    : v.toStringAsFixed(1).replaceAll('.', ',');

String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
