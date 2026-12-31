import 'package:flutter/material.dart';

import '../models/score_basis.dart';

/// Explains what a score means and what it rests on.
class ScoreBasisPanel extends StatelessWidget {
  final ScoreBasis basis;

  const ScoreBasisPanel({super.key, required this.basis});

  static const _text = TextStyle(fontSize: 12, color: Color(0xFF475569), height: 1.4);

  @override
  Widget build(BuildContext context) {
    final (icon, title) = switch (basis.stage) {
      'early' => (Icons.hourglass_bottom, 'Early estimate'),
      'learning' => (Icons.school_outlined, 'Learning your routine'),
      _ => (Icons.verified_user_outlined, 'Familiar with your routine'),
    };
    final learning = basis.learning
        .map((h) => h.daysLogged == 0
            ? '${h.name} (not logged yet)'
            : '${h.name} (${h.daysLogged} of ${h.daysNeeded} days)')
        .join(', ');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: const Color(0xFF334155)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF334155),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(basis.note, style: _text),
          const SizedBox(height: 4),
          const Text(
            'The score shows how close your records are to healthy targets. '
            '100 is best. It is not a diagnosis.',
            style: _text,
          ),
          if (basis.streakDays >= 2) ...[
            const SizedBox(height: 6),
            _line(Icons.local_fire_department_outlined,
                '${basis.streakDays} days in a row logged. Well done!'),
          ],
          if (basis.counted.isNotEmpty) ...[
            const SizedBox(height: 6),
            _line(Icons.check_circle_outline, 'Counted: ${basis.counted.join(', ')}'),
          ],
          if (learning.isNotEmpty) ...[
            const SizedBox(height: 6),
            _line(Icons.more_horiz, 'Not counted yet: $learning'),
          ],
          for (final trend in basis.trends) ...[
            const SizedBox(height: 6),
            _line(
              switch (trend.direction) {
                'improving' => Icons.thumb_up_outlined,
                'worsening' => Icons.priority_high,
                _ => Icons.trending_flat,
              },
              trend.text,
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(IconData icon, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF64748B)),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: _text)),
        ],
      );
}
