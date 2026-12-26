import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import '../../app/strings.dart';
import 'nav_tab_destination.dart';

/// Share tab identity, badges and activation while keeping platform layouts.
class NavDestinations extends StatelessWidget {
  const NavDestinations({
    required this.index,
    required this.count,
    required this.onTap,
    this.capsule = false,
    this.railHeight,
    super.key,
  });
  final int index, count;
  final ValueChanged<int> onTap;
  final bool capsule;
  final double? railHeight;

  static const _tabs = [
    (LingferStrings.tabLibrary, CupertinoIcons.book, CupertinoIcons.book_fill),
    (
      LingferStrings.tabVocab,
      CupertinoIcons.bookmark,
      CupertinoIcons.bookmark_fill,
    ),
    (
      LingferStrings.tabSettings,
      CupertinoIcons.slider_horizontal_3,
      CupertinoIcons.slider_horizontal_3,
    ),
  ];
  Widget _tab(BuildContext context, int i) {
    final (title, icon, active) = _tabs[i];
    final badge = i == 1 ? count : 0;
    void select() {
      if (ModalRoute.of(context)?.isCurrent == false) return;
      HapticFeedback.selectionClick();
      onTap(i);
    }

    if (capsule) {
      return CapsuleTabDestination(
        icon: icon,
        activeIcon: active,
        label: title,
        selected: index == i,
        badgeCount: badge,
        onTap: select,
      );
    }
    final tab = M3NavDestination(
      icon: icon,
      activeIcon: active,
      label: title,
      selected: index == i,
      badgeCount: badge,
      expandRow: railHeight == null,
      onTap: select,
    );
    return railHeight == null ? tab : SizedBox(height: railHeight, child: tab);
  }

  @override
  Widget build(BuildContext context) {
    final children = [for (int i = 0; i < _tabs.length; i++) _tab(context, i)];
    return railHeight == null
        ? Row(children: children)
        : Column(mainAxisSize: MainAxisSize.min, children: children);
  }
}
