import 'package:flutter/widgets.dart';

/// Layout breakpoints. Mobile stacks content; wider screens use grids.
class Breakpoints {
  Breakpoints._();

  static const double tablet = 760;
  static const double desktop = 1180;

  static int chartColumns(double width) {
    if (width >= desktop) return 3;
    if (width >= tablet) return 2;
    return 1;
  }

  static double pagePadding(double width) {
    if (width >= desktop) return 32;
    if (width >= tablet) return 24;
    return 16;
  }
}

/// Centers content and caps its width on very large screens.
class PageContainer extends StatelessWidget {
  const PageContainer({super.key, required this.child, this.maxWidth = 1400});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
