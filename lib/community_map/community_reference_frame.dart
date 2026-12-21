import 'dart:math' as math;

import 'package:flutter/material.dart';

@immutable
class CommunityTimelineEntry {
  const CommunityTimelineEntry({
    required this.id,
    required this.title,
    required this.date,
  });

  final String id;
  final String title;
  final DateTime date;
}

/// Recreates the reference mobile chrome without faking tabs or placing
/// synthetic markers on top of a driver's native map.
class CommunityReferenceFrame extends StatefulWidget {
  const CommunityReferenceFrame({
    super.key,
    required this.map,
    this.timelineEntries = const [],
    this.timelineAnchor,
    this.onTimelineSelected,
    this.onTimelineWindowChanged,
    this.selectedTimelineId,
    this.onNews,
    this.onSearch,
    this.onMenu,
    this.showTimeline = true,
  });

  /// A bounded CommunityMapShell containing the real renderer and its controls.
  final Widget map;
  final List<CommunityTimelineEntry> timelineEntries;
  final DateTime? timelineAnchor;
  final ValueChanged<CommunityTimelineEntry>? onTimelineSelected;
  final ValueChanged<DateTimeRange>? onTimelineWindowChanged;
  final String? selectedTimelineId;
  final VoidCallback? onNews, onSearch, onMenu;
  final bool showTimeline;

  /// Use for engine attribution or notices that must stay above the timeline.
  /// This is a visual overlay: it does not shrink or reset the map's camera.
  static double coveredMapBottomOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_TimelineObstruction>()
          ?.pixels ??
      0;

  @override
  State<CommunityReferenceFrame> createState() =>
      _CommunityReferenceFrameState();
}

class _CommunityReferenceFrameState extends State<CommunityReferenceFrame> {
  late final DateTime _defaultAnchor = DateUtils.dateOnly(DateTime.now());
  bool _collapsed = false;
  int _shiftDays = 0;

  DateTime get _anchor =>
      DateUtils.dateOnly(widget.timelineAnchor ?? _defaultAnchor);
  DateTime get _start => DateUtils.addDaysToDate(_anchor, _shiftDays - 2);

  void _shift(int days) {
    setState(() => _shiftDays += days);
    widget.onTimelineWindowChanged?.call(
      DateTimeRange(start: _start, end: DateUtils.addDaysToDate(_start, 10)),
    );
  }

  void _setCollapsed(bool value) {
    if (_collapsed != value) setState(() => _collapsed = value);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const _ChromeBar(
        key: ValueKey('community-reference-header'),
        height: 44,
        bottomBorder: true,
        child: Center(
          child: Text(
            'Карта',
            style: TextStyle(color: Color(0xff242424), fontSize: 17),
          ),
        ),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final height = math.min(
              154.0,
              math.max(0.0, bounds.maxHeight - 36),
            );
            final show = widget.showTimeline && height >= 84;
            return Stack(
              fit: StackFit.expand,
              children: [
                _TimelineObstruction(
                  pixels: show ? (_collapsed ? 13 : height + 10) : 0,
                  child: widget.map,
                ),
                if (show && !_collapsed)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: height,
                    child: _CommunityTimeline(
                      height: height,
                      start: _start,
                      anchor: _anchor,
                      entries: widget.timelineEntries,
                      selected: widget.selectedTimelineId,
                      onEntry: widget.onTimelineSelected,
                      onShift: _shift,
                    ),
                  ),
                if (show)
                  Positioned(
                    bottom: _collapsed ? 0 : height - 3,
                    left: 0,
                    right: 0,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: GestureDetector(
                        onVerticalDragEnd: (details) {
                          final speed = details.primaryVelocity ?? 0;
                          if (speed > 0) _setCollapsed(true);
                          if (speed < 0) _setCollapsed(false);
                        },
                        child: _TimelineButton(
                          key: const ValueKey('community-timeline-handle'),
                          width: 50,
                          height: 13,
                          icon: Icons.arrow_drop_up,
                          label: _collapsed
                              ? 'Развернуть шкалу'
                              : 'Сдвинуть шкалу',
                          onPressed: _collapsed
                              ? () => _setCollapsed(false)
                              : () => _shift(-2),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      _ChromeBar(
        key: const ValueKey('community-reference-tabs'),
        height: 48,
        topBorder: true,
        child: Row(
          children: [
            _ReferenceTab(
              label: 'Карта',
              icon: Icons.map_outlined,
              selected: true,
              onTap: widget.showTimeline ? () => _setCollapsed(false) : null,
            ),
            _ReferenceTab(
              label: 'Новости',
              icon: Icons.article,
              onTap: widget.onNews,
            ),
            _ReferenceTab(
              label: 'Поиск',
              icon: Icons.search,
              onTap: widget.onSearch,
            ),
            _ReferenceTab(
              label: 'Меню',
              icon: Icons.menu,
              onTap: widget.onMenu,
            ),
          ],
        ),
      ),
    ],
  );
}

class _TimelineObstruction extends InheritedWidget {
  const _TimelineObstruction({required this.pixels, required super.child});
  final double pixels;

  @override
  bool updateShouldNotify(_TimelineObstruction oldWidget) =>
      oldWidget.pixels != pixels;
}

class _ChromeBar extends StatelessWidget {
  const _ChromeBar({
    super.key,
    required this.height,
    required this.child,
    this.topBorder = false,
    this.bottomBorder = false,
  });
  final double height;
  final Widget child;
  final bool topBorder, bottomBorder;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xfff8f8f8),
        border: Border(
          top: topBorder
              ? const BorderSide(color: Color(0xffbbbbbb))
              : BorderSide.none,
          bottom: bottomBorder
              ? const BorderSide(color: Color(0xffaaaaaa))
              : BorderSide.none,
        ),
      ),
      child: child,
    ),
  );
}

class _ReferenceTab extends StatelessWidget {
  const _ReferenceTab({
    required this.label,
    required this.icon,
    this.selected = false,
    this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      selected: selected,
      enabled: onTap != null,
      button: true,
      child: Tooltip(
        message: onTap == null && !selected ? '$label — не подключено' : label,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Icon(
                icon,
                size: 23,
                color: selected
                    ? const Color(0xff007aff)
                    : onTap == null
                    ? const Color(0xffa4a4a4)
                    : const Color(0xff747474),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _TimelineButton extends StatelessWidget {
  const _TimelineButton({
    super.key,
    required this.width,
    required this.height,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final double width, height;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: const Color(0xfff0ffff),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: const BorderSide(color: Color(0xff007aff)),
      ),
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: width,
          height: height,
          child: Center(
            child: Icon(icon, size: 14, color: const Color(0xff006cf2)),
          ),
        ),
      ),
    ),
  );
}

class _CommunityTimeline extends StatelessWidget {
  const _CommunityTimeline({
    required this.height,
    required this.start,
    required this.anchor,
    required this.entries,
    required this.selected,
    required this.onEntry,
    required this.onShift,
  });

  final double height;
  final DateTime start, anchor;
  final List<CommunityTimelineEntry> entries;
  final String? selected;
  final ValueChanged<CommunityTimelineEntry>? onEntry;
  final ValueChanged<int> onShift;

  static const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Шкала встреч',
    child: GestureDetector(
      key: const ValueKey('community-timeline'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final speed = details.primaryVelocity ?? 0;
        if (speed.abs() > 25) onShift(speed > 0 ? -2 : 2);
      },
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xeef4f4f4),
          border: Border(top: BorderSide(color: Color(0xffaaaaaa))),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              left: 18,
              right: 18,
              bottom: 21,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (var i = 0; i < 5; i++) _day(start, i)],
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 1,
              child: Text(
                '${_months[start.month - 1]} ${start.year}',
                style: const TextStyle(fontSize: 12, color: Color(0xff444444)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Positioned(
              left: 0,
              bottom: 20,
              child: _TimelineButton(
                width: 16,
                height: math.min(100.0, height - 27),
                label: 'Более ранние встречи',
                icon: Icons.arrow_right,
                onPressed: () => onShift(-2),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 20,
              child: _TimelineButton(
                width: 16,
                height: math.min(100.0, height - 27),
                label: 'Более поздние встречи',
                icon: Icons.arrow_left,
                onPressed: () => onShift(2),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _day(DateTime start, int index) {
    final day = DateUtils.addDaysToDate(start, index * 2);
    final end = DateUtils.addDaysToDate(day, 2);
    final glyph = DateUtils.isSameDay(day, anchor)
        ? 'Сегодня'
        : '${_days[day.weekday - 1]} ${day.day}';
    final rows = entries.where((event) {
      final date = DateUtils.dateOnly(event.date);
      return !date.isBefore(day) && date.isBefore(end);
    }).toList()..sort((a, b) => a.date.compareTo(b.date));
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: DateUtils.isSameDay(day, anchor)
                  ? const Color(0xfff07676)
                  : const Color(0xffdddddd),
            ),
          ),
        ),
        child: Column(
          children: [
            SizedBox(
              height: math.min(46.0, height / 3),
              child: ListView.builder(
                primary: false,
                itemExtent: 31,
                padding: const EdgeInsets.all(2),
                itemCount: rows.length,
                itemBuilder: (_, i) => _EventChip(
                  event: rows[i],
                  selected: selected == rows[i].id,
                  onEntry: onEntry,
                ),
              ),
            ),
            Align(
              alignment: Alignment.topLeft,
              child: Container(
                margin: const EdgeInsets.only(left: 3, right: 2),
                height: 28,
                color: const Color(0xffffd800),
                alignment: Alignment.topLeft,
                padding: const EdgeInsets.only(left: 3, top: 3),
                child: Text(
                  glyph,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xff47412a),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventChip extends StatelessWidget {
  const _EventChip({
    required this.event,
    required this.selected,
    required this.onEntry,
  });
  final CommunityTimelineEntry event;
  final bool selected;
  final ValueChanged<CommunityTimelineEntry>? onEntry;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: event.title,
    child: Material(
      color: selected ? const Color(0xffd9fbff) : Colors.white,
      elevation: selected ? 2 : 0,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: Color(0xff8adce5)),
      ),
      child: InkWell(
        key: ValueKey('community-event-${event.id}'),
        onTap: onEntry == null ? null : () => onEntry!(event),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              const Icon(Icons.event, color: Color(0xff009eae), size: 12),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xff222222),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
