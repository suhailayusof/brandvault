import 'package:material_ui/material_ui.dart';

/// Where an asset stands with its expiry date.
enum ExpiryState { none, valid, soon, expired }

class Expiry {
  final ExpiryState state;

  /// Days until expiry (negative if it has already expired).
  final int daysLeft;

  /// Short text for badges, e.g. "Expires in 5 days".
  final String label;

  const Expiry(this.state, this.daysLeft, this.label);
}

/// Works out the expiry state from a date saved as "YYYY-MM-DD".
/// An asset is still usable on its expiry date and expires the day after.
Expiry expiryOf(String? date, {int soonDays = 30}) {
  const none = Expiry(ExpiryState.none, 0, '');
  if (date == null || date.isEmpty) return none;

  final parsed = DateTime.tryParse(date);
  if (parsed == null) return none;

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(parsed.year, parsed.month, parsed.day);
  final days = day.difference(today).inDays;

  if (days < 0) {
    return Expiry(
      ExpiryState.expired,
      days,
      days == -1 ? 'Expired yesterday' : 'Expired ${-days} days ago',
    );
  }
  if (days == 0) return const Expiry(ExpiryState.soon, 0, 'Expires today');
  if (days == 1) return const Expiry(ExpiryState.soon, 1, 'Expires tomorrow');
  if (days <= soonDays) {
    return Expiry(ExpiryState.soon, days, 'Expires in $days days');
  }
  return Expiry(ExpiryState.valid, days, 'Valid');
}

/// Formats a date as "YYYY-MM-DD" (the format stored in the database).
String dateToIso(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

Color expiryColor(ExpiryState state) {
  switch (state) {
    case ExpiryState.expired:
      return const Color(0xFFC62828);
    case ExpiryState.soon:
      return const Color(0xFFD98E04);
    case ExpiryState.valid:
      return const Color(0xFF2E7D32);
    case ExpiryState.none:
      return const Color(0xFF757575);
  }
}

/// A small coloured pill, e.g. "Expires in 5 days" or "Expired 3 days ago".
class ExpiryBadge extends StatelessWidget {
  final Expiry expiry;

  const ExpiryBadge(this.expiry, {super.key});

  @override
  Widget build(BuildContext context) {
    if (expiry.state == ExpiryState.none) return const SizedBox.shrink();

    final color = expiryColor(expiry.state);
    final icon = expiry.state == ExpiryState.expired
        ? Icons.event_busy
        : (expiry.state == ExpiryState.soon
            ? Icons.schedule
            : Icons.event_available);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            expiry.label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}