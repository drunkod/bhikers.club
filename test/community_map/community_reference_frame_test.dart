import 'package:bhikers_club/community_map/community_map_shell.dart';
import 'package:bhikers_club/community_map/community_reference_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('390dp reference chrome, active map and functional timeline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const header = ValueKey('community-reference-header');
    const tabs = ValueKey('community-reference-tabs');
    const panel = ValueKey('community-layer-panel');
    const timeline = ValueKey('community-timeline');
    const handle = ValueKey('community-timeline-handle');
    const eventKey = ValueKey('community-event-meetup-02');
    String? selection;
    DateTimeRange? range;
    var mapTaps = 0;
    var zooms = 0;
    var menus = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommunityReferenceFrame(
            timelineAnchor: DateTime(2026, 12, 21),
            timelineEntries: [
              CommunityTimelineEntry(
                id: 'meetup-02',
                title: 'Демо: встреча 2',
                date: DateTime(2026, 12, 21, 10, 30),
              ),
            ],
            onTimelineSelected: (entry) => selection = entry.id,
            onTimelineWindowChanged: (value) => range = value,
            onMenu: () {
              menus++;
            },
            map: CommunityMapShell(
              map: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  mapTaps++;
                },
                child: const ColoredBox(color: Color(0xff9aabca)),
              ),
              selectedBase: 'osm',
              enabledLayers: const {'meetups'},
              availableLayers: const {'meetups'},
              availableBases: const {'osm'},
              onBaseChanged: (_) {},
              onLayerChanged: (_, __) {},
              onZoomIn: () {
                zooms++;
              },
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getRect(find.byKey(header)),
      const Rect.fromLTWH(0, 0, 390, 44),
    );
    expect(
      tester.getRect(find.byKey(tabs)),
      const Rect.fromLTWH(0, 796, 390, 48),
    );
    expect(
      tester.getRect(find.byKey(timeline)),
      const Rect.fromLTWH(0, 642, 390, 154),
    );
    expect(
      tester.getRect(find.byKey(handle)),
      const Rect.fromLTWH(170, 632, 50, 13),
    );
    final plus = find.byTooltip('Приблизить');
    final minus = find.byTooltip('Отдалить — не подключено');
    expect(
      tester.getRect(plus).expandToInclude(tester.getRect(minus)),
      const Rect.fromLTWH(10, 54, 34, 65),
    );
    await tester.tap(plus);
    await tester.tap(minus);
    expect(zooms, 1);
    await tester.tap(find.byTooltip('Слои карты'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(panel)),
      const Rect.fromLTWH(237, 54, 143, 438),
    );
    await tester.tapAt(const Offset(140, 320));
    await tester.pumpAndSettle();
    expect(mapTaps, 1);
    expect(find.byKey(panel), findsNothing);
    await tester.tap(find.byKey(eventKey));
    await tester.pumpAndSettle();
    expect(selection, 'meetup-02');

    await tester.tap(find.byKey(handle));
    await tester.pumpAndSettle();
    expect(range?.start, DateTime(2026, 12, 17));
    await tester.fling(find.byKey(handle), const Offset(0, 90), 500);
    await tester.pumpAndSettle();
    expect(find.byKey(timeline), findsNothing);
    await tester.tap(find.byTooltip('Карта'));
    await tester.pumpAndSettle();
    expect(find.byKey(timeline), findsOneWidget);
    await tester.tap(find.byTooltip('Меню'));
    expect(menus, 1);
    expect(find.byTooltip('Поиск — не подключено'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
