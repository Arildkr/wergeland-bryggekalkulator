import 'dart:convert';

class Batch {
  final String id;
  final int number;
  final String name;
  final DateTime date;
  final double og;
  final double fg;
  final double abv;
  final String notes;
  final String style;
  final String yeastStrain;

  const Batch({
    required this.id,
    required this.number,
    required this.name,
    required this.date,
    required this.og,
    required this.fg,
    required this.abv,
    this.notes = '',
    this.style = '',
    this.yeastStrain = '',
  });

  /// Versjon 1.0.0 lagret feil OG når refraktometer var i bruk (f.eks. -0,139),
  /// mens FG og ABV ble riktige. Da kan OG regnes tilbake fra ABV-formelen.
  Batch repaired() {
    if (og >= 0.98 && og <= 1.3) return this;
    if (abv <= 0 || fg <= 0) return this;
    final k = abv * 0.794 / (76.08 * fg);
    return Batch(
      id: id,
      number: number,
      name: name,
      date: date,
      og: (fg + 1.775 * k) / (1 + k),
      fg: fg,
      abv: abv,
      notes: notes,
      style: style,
      yeastStrain: yeastStrain,
    );
  }

  Batch copyWith({
    String? name,
    String? notes,
    String? style,
    String? yeastStrain,
  }) {
    return Batch(
      id: id,
      number: number,
      name: name ?? this.name,
      date: date,
      og: og,
      fg: fg,
      abv: abv,
      notes: notes ?? this.notes,
      style: style ?? this.style,
      yeastStrain: yeastStrain ?? this.yeastStrain,
    );
  }

  Map<String, dynamic> toJson() => {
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
      };

  factory Batch.fromJson(Map<String, dynamic> json) => Batch(
        id: json['id'] as String,
        number: json['number'] as int,
        name: json['name'] as String,
        date: DateTime.parse(json['date'] as String),
        og: (json['og'] as num).toDouble(),
        fg: (json['fg'] as num).toDouble(),
        abv: (json['abv'] as num).toDouble(),
        notes: json['notes'] as String? ?? '',
        style: json['style'] as String? ?? '',
        yeastStrain: json['yeastStrain'] as String? ?? '',
      );

  /// Leser alle batcher som lar seg lese. [damaged] er true hvis noe ikke gjorde
  /// det, slik at én ødelagt oppføring ikke tar med seg resten av loggen.
  static ({List<Batch> batches, bool damaged}) listFromJson(String jsonStr) {
    final batches = <Batch>[];
    var damaged = false;
    try {
      for (final e in jsonDecode(jsonStr) as List) {
        try {
          batches.add(Batch.fromJson(e as Map<String, dynamic>).repaired());
        } catch (_) {
          damaged = true;
        }
      }
    } catch (_) {
      damaged = true;
    }
    return (batches: batches, damaged: damaged);
  }

  static String listToJson(List<Batch> batches) {
    return jsonEncode(batches.map((b) => b.toJson()).toList());
  }
}
