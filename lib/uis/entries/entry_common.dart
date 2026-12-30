import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../provider/auth_provider.dart';
import '../../widgets/app_bottom_nav.dart';
import '../../widgets/components.dart';
import '../../widgets/profile_icon.dart';

class EntryValidators {
  /// [maxLength] matches the server's column size, so the record can be synced.
  static String? requiredText(String? v, String label, {int maxLength = 100}) {
    if (v == null || v.trim().isEmpty) return 'Please enter $label';
    if (v.trim().length > maxLength) return 'Use at most $maxLength characters';
    return null;
  }

  static String? weightKg(String? v, {required String height}) {
    final rangeError = doubleRange(v, min: 15, max: 350, label: 'Weight (kg)');
    if (rangeError != null) return rangeError;
    final h = double.tryParse(height.trim());
    if (h == null || h <= 0) return null;
    final bmi = double.parse(v!.trim()) / ((h / 100) * (h / 100));
    // The server cannot store a BMI of 100 or more; in practice it is a typo
    return bmi >= 99.95 ? 'Check height and weight (BMI ${bmi.round()})' : null;
  }

  static String? intRange(
    String? v, {
    required int min,
    required int max,
    required String label,
    bool optional = false,
  }) {
    final clean = v?.trim() ?? '';
    if (clean.isEmpty) {
      return optional ? null : 'Please enter $label';
    }
    final parsed = int.tryParse(clean);
    if (parsed == null) return '$label must be a whole number';
    if (parsed < min || parsed > max) {
      return '$label must be between $min and $max';
    }
    return null;
  }

  static String? doubleRange(
    String? v, {
    required double min,
    required double max,
    required String label,
    bool optional = false,
  }) {
    final clean = v?.trim() ?? '';
    if (clean.isEmpty) {
      return optional ? null : 'Please enter $label';
    }
    final parsed = double.tryParse(clean);
    if (parsed == null) return '$label must be a valid number';
    if (parsed < min || parsed > max) {
      return '$label must be between $min and $max';
    }
    return null;
  }
}

InputDecoration entryInputDecoration(String label, IconData icon) {
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: const Color(0xFF2E7D32)),
    filled: true,
    fillColor: Colors.green[50],
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  );
}

class EntryPageScaffold extends ConsumerWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final int navIndex;
  final Widget body;
  final PreferredSizeWidget? bottom;

  const EntryPageScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.navIndex,
    required this.body,
    this.bottom,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF4CAF50),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          const ProfileIcon(),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white),
            onPressed: () async {
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  '/Login',
                  (_) => false,
                );
              }
            },
          ),
        ],
        bottom: bottom,
      ),
      body: body,
      bottomNavigationBar: AppBottomNavigationBar(
        selectedIndex: navIndex,
        onTap: (idx) => dashboardWidget(context, idx),
      ),
    );
  }
}

class CommonHistory extends ConsumerWidget {
  final String title;
  final String subtitle;
  final String? badgeText;
  final Color badgeColor;
  final IconData icon;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const CommonHistory({
    super.key,
    required this.title,
    required this.subtitle,
    this.badgeText,
    this.badgeColor = const Color(0xFF2E7D32),
    this.icon = Icons.check_circle_outline,
    required this.onEdit,
    required this.onDelete,
  });

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete Record'),
        content: const Text('Are you sure you want to delete this entry?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) onDelete();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: badgeColor.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: badgeColor, size: 22),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
            if (badgeText != null && badgeText!.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeText!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: Colors.grey[700]),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, color: Color(0xFF2E7D32)),
              tooltip: 'Edit',
              onPressed: onEdit,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              tooltip: 'Delete',
              onPressed: () => _confirmDelete(context),
            ),
          ],
        ),
      ),
    );
  }
}
