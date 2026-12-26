import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Animate from the visible position, even when a second selection interrupts
/// a previous one. The router remains authoritative throughout a gesture.
class NavIndicatorTrack extends StatefulWidget {
  const NavIndicatorTrack({
    required this.index,
    required this.onSelected,
    required this.indicator,
    required this.destinations,
    this.slotWidth,
    this.inset = 0,
    super.key,
  });
  final int index;
  final ValueChanged<int> onSelected;
  final Widget Function(double position) indicator;
  final Widget destinations;
  final double? slotWidth;
  final double inset;

  @override
  State<NavIndicatorTrack> createState() => _TrackState();
}

class _TrackState extends State<NavIndicatorTrack>
    with SingleTickerProviderStateMixin {
  int get _index => widget.index.clamp(0, 2);
  late final AnimationController _position = AnimationController(
    vsync: this,
    lowerBound: 0,
    upperBound: 2,
    value: _index.toDouble(),
  );
  bool _reduce = false;
  bool _rtl = false;
  bool _dragging = false;
  bool _blocked = false;
  final _pointers = <int>{};
  int _candidate = 0;
  double _raw = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final rtl =
        Directionality.of(context) == TextDirection.rtl &&
        widget.slotWidth != null;
    if (rtl != _rtl) {
      _dragging = false;
      _rtl = rtl;
      _position.value = _index.toDouble();
    }
    if (reduce != _reduce) {
      _reduce = reduce;
      if (_dragging) {
        _position.value = reduce ? _candidate.toDouble() : _raw;
      } else if (reduce) {
        _position.value = _index.toDouble();
      }
    }
  }

  @override
  void didUpdateWidget(NavIndicatorTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index ||
        widget.slotWidth != oldWidget.slotWidth) {
      _dragging = false;
      _settle();
    }
  }

  void _settle() {
    final target = _index.toDouble();
    if (_reduce || (_position.value - target).abs() < .002) {
      _position.value = target;
    } else {
      _position.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _preview(Offset point) {
    if (!_dragging || _blocked) return;
    final x = (point.dx - widget.inset) / widget.slotWidth! - .5;
    _raw = (_rtl ? 2 - x : x).clamp(0.0, 2.0);
    final next = _raw.round();
    if (_candidate != next) {
      _candidate = next;
      HapticFeedback.selectionClick();
    }
    _position.value = _reduce ? next.toDouble() : _raw;
  }

  void _finish({bool commit = false}) {
    if (!_dragging) return;
    _dragging = false;
    final chosen = _candidate;
    _settle();
    if (commit &&
        !_blocked &&
        chosen != _index &&
        ModalRoute.of(context)?.isCurrent != false) {
      widget.onSelected(chosen);
    }
  }

  void _down(PointerDownEvent event) {
    _pointers.add(event.pointer);
    _blocked = _pointers.length > 1;
    if (_blocked) _finish();
  }

  @override
  Widget build(BuildContext context) {
    final track = AnimatedBuilder(
      animation: _position,
      child: widget.destinations,
      builder: (_, row) => Stack(
        children: [
          widget.indicator(_rtl ? 2 - _position.value : _position.value),
          row!,
        ],
      ),
    );
    if (widget.slotWidth == null || widget.slotWidth! <= 0) return track;
    return Listener(
      onPointerDown: _down,
      onPointerCancel: (e) {
        _pointers.remove(e.pointer);
        _finish();
      },
      onPointerUp: (e) => _pointers.remove(e.pointer),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onHorizontalDragStart: (d) {
          if (_blocked) return;
          _dragging = true;
          _candidate = _index;
          _preview(d.localPosition);
        },
        onHorizontalDragUpdate: (d) => _preview(d.localPosition),
        onHorizontalDragCancel: () => _finish(),
        onHorizontalDragEnd: (_) => _finish(commit: true),
        child: track,
      ),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }
}
