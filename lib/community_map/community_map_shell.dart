/// The Flutter chrome for both native map drivers. No renderer or transport.
library;

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'community_reference_frame.dart';

const communityMapBases = <String, String>{
  'osm': 'Основная',
  'cycle': 'Велосипедная',
  'topo': 'Рельефная',
};

const communityMapLayers = <String, String>{
  'online': 'Онлайн',
  'meetups': 'Встречи',
  'newcomers': 'Новички',
  'parking': 'Парковки',
  'workshops': 'Мастерские',
  'shops': 'Магазины',
  'districts': 'Районы города',
};
const communityRouteLayers = <String, String>{
  'cycleways': 'Велодороги',
  'beginner': 'Для новичков',
  'amateur': 'Для любителей',
  'userRoutes': 'Добавить',
};

const _icons = <String, String>{
  'online': 'now',
  'meetups': 'event',
  'newcomers': 'users',
  'parking': 'park',
  'workshops': 'master',
  'shops': 'shop',
};

typedef CommunityLayerChanged = void Function(String layerId, bool visible);

/// The engine remains mounted while menus open. Map data, national basemap,
/// camera, geolocation and the current user's preferences stay with the host.
class CommunityMapShell extends StatefulWidget {
  const CommunityMapShell({
    super.key,
    required this.map,
    required this.selectedBase,
    required this.enabledLayers,
    required this.availableBases,
    required this.availableLayers,
    required this.onBaseChanged,
    required this.onLayerChanged,
    this.onZoomIn,
    this.onZoomOut,
    this.onDrawRoute,
    this.notice,
    this.onRetry,
    this.noticeActionLabel = 'Повторить',
  });

  final Widget map;
  final String selectedBase;
  final Set<String> enabledLayers, availableBases, availableLayers;
  final ValueChanged<String> onBaseChanged;
  final CommunityLayerChanged onLayerChanged;
  final VoidCallback? onZoomIn, onZoomOut;

  /// Enters the host's fullscreen route editor. Use null if unsupported.
  /// This is deliberately separate from visibility of saved 'userRoutes'.
  final VoidCallback? onDrawRoute;

  /// Optional localized offline/empty/error message. Never conceals all tiles.
  final String? notice;
  final VoidCallback? onRetry;
  final String noticeActionLabel;

  @override
  State<CommunityMapShell> createState() => _CommunityMapShellState();
}

class _CommunityMapShellState extends State<CommunityMapShell> {
  bool _compactOpen = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, size) {
        final compact = size.maxWidth <= 767;
        final open = !compact || _compactOpen;
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.map,
            Positioned(
              left: 10,
              top: 10,
              child: SafeArea(
                right: false,
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Panel(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _Action(
                            label: 'Приблизить',
                            icon: Icons.add,
                            onTap: widget.onZoomIn,
                            width: 34,
                            height: 32,
                            iconSize: 19,
                          ),
                          const SizedBox(
                            width: 34,
                            child: Divider(
                              height: 1,
                              thickness: 1,
                              color: Color(0xffb7b7b7),
                            ),
                          ),
                          _Action(
                            label: 'Отдалить',
                            icon: Icons.remove,
                            onTap: widget.onZoomOut,
                            width: 34,
                            height: 32,
                            iconSize: 19,
                          ),
                        ],
                      ),
                    ),
                    if (widget.onDrawRoute != null) ...[
                      const SizedBox(height: 8),
                      _Panel(
                        child: _Action(
                          label: 'Полный экран: нарисовать маршрут',
                          icon: Icons.fullscreen,
                          onTap: widget.onDrawRoute,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              bottom: 10,
              child: SafeArea(
                left: false,
                child: Align(
                  alignment: Alignment.topRight,
                  child: TapRegion(
                    onTapOutside: compact && open
                        ? (_) => setState(() => _compactOpen = false)
                        : null,
                    child: _Panel(
                      child: open
                          ? SizedBox(
                              key: const ValueKey('community-layer-panel'),
                              width: math.min(
                                143.0,
                                math.max(80.0, size.maxWidth - 26),
                              ),
                              height: math.min(
                                438.0,
                                math.max(0.0, size.maxHeight - 20),
                              ),
                              child: SingleChildScrollView(
                                key: const ValueKey('community-layer-list'),
                                padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final e in communityMapBases.entries)
                                      _SelectionRow(
                                        id: e.key,
                                        title: e.value,
                                        radio: true,
                                        selected: widget.selectedBase == e.key,
                                        available: widget.availableBases
                                            .contains(e.key),
                                        onTap: () =>
                                            widget.onBaseChanged(e.key),
                                      ),
                                    const Divider(
                                      height: 12,
                                      thickness: 1,
                                      color: Color(0xffdddede),
                                    ),
                                    for (final group in {
                                      'На карте': communityMapLayers,
                                      'Маршруты': communityRouteLayers,
                                    }.entries) ...[
                                      Semantics(
                                        header: true,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            top: 5,
                                            bottom: 2,
                                          ),
                                          child: Text(
                                            group.key,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ),
                                      for (final e in group.value.entries)
                                        _SelectionRow(
                                          id: e.key,
                                          title: e.value,
                                          selected: widget.enabledLayers
                                              .contains(e.key),
                                          available: widget.availableLayers
                                              .contains(e.key),
                                          onTap: () => widget.onLayerChanged(
                                            e.key,
                                            !widget.enabledLayers.contains(
                                              e.key,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            )
                          : _Action(
                              label: 'Слои карты',
                              icon: Icons.layers_outlined,
                              onTap: () => setState(() => _compactOpen = true),
                            ),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.notice != null)
              Positioned(
                left: 12,
                right: 12,
                bottom:
                    28 + CommunityReferenceFrame.coveredMapBottomOf(context),
                child: SafeArea(
                  top: false,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: _Panel(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(widget.notice!),
                              ),
                            ),
                            if (widget.onRetry != null)
                              TextButton(
                                onPressed: widget.onRetry,
                                child: Text(widget.noticeActionLabel),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 3,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(5),
      side: const BorderSide(color: Color(0xffb7b7b7)),
    ),
    child: DefaultTextStyle(
      style: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 12,
        height: 1.18,
        color: Color(0xff222222),
      ),
      child: child,
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action({
    required this.label,
    required this.icon,
    this.onTap,
    this.width = 44,
    this.height = 44,
    this.iconSize = 23,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final double width, height, iconSize;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: onTap == null ? '$label — не подключено' : label,
    child: Semantics(
      button: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: width,
          height: height,
          child: Center(
            child: Icon(
              icon,
              size: iconSize,
              color: onTap == null
                  ? const Color(0xff898989)
                  : const Color(0xff222222),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SelectionRow extends StatelessWidget {
  const _SelectionRow({
    required this.id,
    required this.title,
    required this.selected,
    required this.available,
    required this.onTap,
    this.radio = false,
  });
  final String id, title;
  final bool selected, available, radio;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final file = _icons[id];
    final color = available ? const Color(0xff222222) : const Color(0xff777777);
    return Semantics(
      label: title,
      checked: selected,
      enabled: available,
      inMutuallyExclusiveGroup: radio,
      onTap: available ? onTap : null,
      child: ExcludeSemantics(
        child: InkWell(
          key: ValueKey('community-map-$id'),
          onTap: available ? onTap : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: file != null ? 33 : 20),
            child: Row(
              children: [
                Icon(
                  radio
                      ? (selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked)
                      : (selected
                            ? Icons.check_box
                            : Icons.check_box_outline_blank),
                  color: selected && available
                      ? const Color(0xff0879ef)
                      : color,
                  size: 14,
                ),
                const SizedBox(width: 5),
                if (file != null) ...[
                  SvgPicture.asset(
                    'src/resources/community_map/icons/$file.svg',
                    width: 24,
                    height: 28,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(title, style: TextStyle(color: color)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
