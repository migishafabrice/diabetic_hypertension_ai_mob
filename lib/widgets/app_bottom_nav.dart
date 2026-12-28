import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class AppBottomNavigationBar extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;
  const AppBottomNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  State<AppBottomNavigationBar> createState() => _AppBottomNavigationBarState();
}

class _AppBottomNavigationBarState extends State<AppBottomNavigationBar> {
  final GlobalKey _medicationKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(bottom: bottomInset),
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        border: const Border(
          top: BorderSide(color: Color(0xFFA5D6A7), width: 1.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SizedBox(
        height: 56,
        child: LayoutBuilder(
          builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 360;
          final iconPadding = isNarrow ? 5.0 : 6.0;
          final iconSize = isNarrow ? 18.0 : 20.0;
          final spacing = isNarrow ? 8.0 : 10.0;

          final items = [
            BottomNavItem(
              icon: CupertinoIcons.home,
              label: 'Home',
              isSelected: widget.selectedIndex == 0,
              onTap: () => widget.onTap(0),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              icon: CupertinoIcons.heart,
              label: 'Heart',
              isSelected: widget.selectedIndex == 1,
              onTap: () => widget.onTap(1),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              icon: CupertinoIcons.drop,
              label: 'Diabetes',
              isSelected: widget.selectedIndex == 2,
              onTap: () => widget.onTap(2),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              icon: Icons.fastfood,
              label: 'Food',
              isSelected: widget.selectedIndex == 3,
              onTap: () => widget.onTap(3),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              icon: Icons.directions_run,
              label: 'Activity',
              isSelected: widget.selectedIndex == 4,
              onTap: () => widget.onTap(4),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              key: _medicationKey,
              icon: Icons.medical_services,
              label: 'Medication',
              isSelected: widget.selectedIndex == 5,
              onTap: () => widget.onTap(5),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              icon: Icons.line_weight,
              label: 'BMI',
              isSelected: widget.selectedIndex == 6,
              onTap: () => widget.onTap(6),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              icon: Icons.sentiment_dissatisfied,
              label: 'Symptoms',
              isSelected: widget.selectedIndex == 7,
              onTap: () => widget.onTap(7),
              padding: iconPadding,
              iconSize: iconSize,
            ),
            SizedBox(width: spacing),
            BottomNavItem(
              icon: Icons.assessment_outlined,
              label: 'Reports',
              isSelected: widget.selectedIndex == 8,
              onTap: () => widget.onTap(8),
              padding: iconPadding,
              iconSize: iconSize,
            ),
          ];

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: items,
            ),
          );
        },
      ),
    ),
  );
}
}

class BottomNavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final double padding;
  final double iconSize;

  const BottomNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.padding = 6.0,
    this.iconSize = 20.0,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: isSelected
                ? Colors.white
                : const Color(0xFFC8E6C9).withValues(alpha: 0.4),
            shape: BoxShape.circle,
            border: isSelected
                ? Border.all(color: const Color(0xFF2E7D32), width: 1.5)
                : Border.all(color: Colors.transparent, width: 1.5),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: isSelected
                ? const Color(0xFF1B5E20)
                : const Color(0xFF2E7D32),
          ),
        ),
      ),
    );
  }
}
