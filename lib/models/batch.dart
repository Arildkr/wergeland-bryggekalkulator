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

  const Batch({
    required this.id,
    required this.number,
    required this.name,
    required this.date,
    required this.og,
    required this.fg,
    required this.abv,
    this.notes = '',
  });

  Batch copyWith({
    String? name,
    String? notes,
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
      );

  static List<Batch> listFromJson(String jsonStr) {
    final list = jsonDecode(jsonStr) as List;
    return list.map((e) => Batch.fromJson(e as Map<String, dynamic>)).toList();
  }

  static String listToJson(List<Batch> batches) {
    return jsonEncode(batches.map((b) => b.toJson()).toList());
  }
}
