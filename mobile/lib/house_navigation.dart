import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'house_style.dart';

class HouseNavigation extends StatelessWidget {
  const HouseNavigation({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _tabs = [
    ('Home', Icons.home_outlined, Icons.home_rounded),
    ('Menu', Icons.menu_book_outlined, Icons.menu_book_rounded),
    ('My orders', Icons.receipt_long_outlined, Icons.receipt_long_rounded),
    ('Ask AI', Icons.auto_awesome_outlined, Icons.auto_awesome_rounded),
    (
      'My Table',
      Icons.table_restaurant_outlined,
      Icons.table_restaurant_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final travel = houseMotion(context, 180);
    final labelHeight = MediaQuery.textScalerOf(context).scale(11) * 2.5;
    return CinemaGlass(
      blur: true,
      child: SizedBox(
        height: 51 + labelHeight,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final slot = bounds.maxWidth / _tabs.length;
            return Stack(
              children: [
                Positioned(
                  top: 4,
                  bottom: 5,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: AnimatedAlign(
                      duration: travel,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment(
                        2 * selectedIndex / (_tabs.length - 1) - 1,
                        0,
                      ),
                      child: SizedBox(
                        width: slot,
                        child: Center(
                          child: DecoratedBox(
                            key: const ValueKey('tab-highlight'),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [houseSelection, houseDeepRed],
                              ),
                              borderRadius: BorderRadius.circular(13),
                              boxShadow: const [
                                BoxShadow(
                                  color: houseShadow,
                                  blurRadius: 6,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            child: SizedBox(
                              width: math.min(80, slot * .92),
                              height: double.infinity,
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: Container(
                                  width: 25,
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: houseBrick,
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        Expanded(child: _tab(context, i, labelHeight)),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int index, double labelHeight) {
    final (label, icon, activeIcon) = _tabs[index];
    final selected = index == selectedIndex;
    void select() => onSelected(index);
    return Semantics(
      label: label,
      button: true,
      selected: selected,
      onTap: select,
      child: InkWell(
        onTap: select,
        excludeFromSemantics: true,
        focusColor: houseSelection.withValues(alpha: .48),
        child: ExcludeSemantics(
          child: Column(
            children: [
              SizedBox(
                height: 49,
                child: Center(
                  child: AnimatedSlide(
                    duration: houseMotion(context, 180),
                    curve: Curves.easeOutCubic,
                    offset: selected ? const Offset(0, -.12) : Offset.zero,
                    child: Icon(
                      selected ? activeIcon : icon,
                      color: selected ? houseInk : glassMuted,
                      size: 24,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: labelHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      color: selected ? houseInk : glassMuted,
                      fontSize: 11,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
