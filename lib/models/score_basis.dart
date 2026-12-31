/// A habit with too few days of records to be judged yet.
class LearningHabit {
  final String area; // diet | exercise | medicationAdherence
  final int daysLogged;
  final int daysNeeded;

  const LearningHabit({
    required this.area,
    required this.daysLogged,
    required this.daysNeeded,
  });

  String get name => switch (area) {
        'medicationAdherence' => 'medication',
        'exercise' => 'activity',
        'diet' => 'meals',
        _ => area,
      };

  String get guidance => daysLogged == 0
      ? 'Nothing logged yet for $name. It is scored after $daysNeeded days of records, '
          'and does not lower your score until then.'
      : 'Good start: $name logged on $daysLogged of the $daysNeeded days needed. '
          'It does not affect your score yet.';
}

/// How the user's readings compare with their own usual ones.
class PersonalTrend {
  final String direction; // improving | steady | worsening
  final String text;

  const PersonalTrend({required this.direction, required this.text});
}

/// What a score rests on, so the user knows how much to trust it.
class ScoreBasis {
  final String stage; // early | learning | familiar
  final int daysRecorded;
  final int streakDays;
  final String note;
  final List<String> counted;
  final List<LearningHabit> learning;
  final List<PersonalTrend> trends;

  const ScoreBasis({
    required this.stage,
    required this.daysRecorded,
    required this.streakDays,
    required this.note,
    this.counted = const [],
    this.learning = const [],
    this.trends = const [],
  });

  bool get isEarly => stage == 'early';

  LearningHabit? learningHabit(String area) =>
      learning.where((h) => h.area.toLowerCase() == area.toLowerCase()).firstOrNull;

  /// Null when the server is older than the app and does not send it.
  static ScoreBasis? fromJson(dynamic json) {
    if (json is! Map || json['stage'] is! String) return null;
    Iterable<Map> maps(dynamic list) => list is List ? list.whereType<Map>() : const [];
    int number(dynamic value) => value is num ? value.toInt() : 0;
    return ScoreBasis(
      stage: json['stage'] as String,
      daysRecorded: number(json['daysRecorded']),
      streakDays: number(json['streakDays']),
      note: (json['note'] ?? '').toString(),
      counted: json['counted'] is List
          ? (json['counted'] as List).map((e) => e.toString()).toList()
          : const [],
      learning: [
        for (final h in maps(json['learning']))
          LearningHabit(
            area: h['area'].toString(),
            daysLogged: number(h['daysLogged']),
            daysNeeded: number(h['daysNeeded']),
          ),
      ],
      trends: [
        for (final t in maps(json['trends']))
          PersonalTrend(direction: t['direction'].toString(), text: t['text'].toString()),
      ],
    );
  }
}
