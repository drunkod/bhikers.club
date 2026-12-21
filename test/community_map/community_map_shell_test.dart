import 'package:bhikers_club/community_map/community_map_dialogs.dart';
import 'package:bhikers_club/community_map/community_map_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> mount(WidgetTester tester, Widget content, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: content)));
}

void main() {
  testWidgets('phone: exact groups; changes are controlled; map sees tap outside', (tester) async {
    var base = 'osm';
    var layers = <String>{};
    var taps = 0;
    var drawActions = 0;
    await mount(tester, StatefulBuilder(builder: (_, render) => CommunityMapShell(
      map: GestureDetector(behavior: HitTestBehavior.opaque,
        onTap: () { taps++; }, child: const ColoredBox(color: Colors.green)),
      selectedBase: base, enabledLayers: layers,
      availableBases: const {'osm', 'cycle'}, availableLayers: const {'parking', 'userRoutes'},
      onBaseChanged: (id) => render(() => base = id),
      onLayerChanged: (id, value) => render(() {
        layers = {...layers};
        if (value) { layers.add(id); } else { layers.remove(id); }
      }),
      onDrawRoute: () { drawActions++; },
    )));
    expect(find.text('На карте'), findsNothing);
    await tester.tap(find.byTooltip('Слои карты'));
    await tester.pumpAndSettle();
    expect(find.text('На карте'), findsOneWidget);
    expect(find.text('Маршруты'), findsOneWidget);
    expect(find.text('Онлайн'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('community-map-cycle')));
    await tester.pumpAndSettle();
    expect(base, 'cycle');
    await tester.tap(find.byKey(const ValueKey('community-map-topo')));
    await tester.pumpAndSettle();
    expect(base, 'cycle'); // unsupported by this test driver
    await tester.tap(find.byKey(const ValueKey('community-map-parking')));
    await tester.pumpAndSettle();
    expect(layers, {'parking'});
    await tester.tap(find.byKey(const ValueKey('community-map-userRoutes')));
    await tester.pumpAndSettle();
    expect(layers, {'parking', 'userRoutes'});
    expect(drawActions, 0); // visibility of saved routes only
    await tester.tapAt(const Offset(90, 370));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('На карте'), findsNothing);
    await tester.tap(find.byTooltip('Полный экран: нарисовать маршрут'));
    expect(drawActions, 1);
  });

  testWidgets('wide viewport opens layers immediately; offline status can retry', (tester) async {
    var retries = 0;
    await mount(tester, CommunityMapShell(map: const ColoredBox(color: Colors.white),
      selectedBase: 'osm', enabledLayers: const {}, availableBases: const {'osm'},
      availableLayers: const {}, onBaseChanged: (_) {}, onLayerChanged: (_, __) {},
      notice: 'Офлайн', onRetry: () { retries++; }), size: const Size(960, 720));
    expect(find.text('На карте'), findsOneWidget);
    expect(find.text('Офлайн'), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    expect(retries, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('route requires both fields and returns reference metadata only after save', (tester) async {
    CommunityRouteDescription? saved;
    await mount(tester, Builder(builder: (context) => TextButton(
      onPressed: () async { saved = await showCommunityRouteDialog(context); },
      child: const Text('Маршрут'))));
    await tester.tap(find.text('Маршрут'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Сохранить')).onPressed, isNull);
    await tester.tap(find.text('Выберите куда'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('На работу').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Сохранить')).onPressed, isNull);
    await tester.tap(find.text('Выберите как часто'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Каждый день').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(saved?.purpose, 'work');
    expect(saved?.frequency, 'everyday');
    await tester.tap(find.text('Маршрут'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
  });
  testWidgets('a linked demo post navigates separately from optional details', (tester) async {
    await mount(tester, Builder(builder: (context) => Column(children: [
      TextButton(onPressed: () => activateCommunityMapFeature(context,
        title: 'Выезд клуба', summary: 'Встречаемся в 10:30',
        localPostId: 'meetup-02', showDetails: false),
        child: const Text('Встреча')),
      TextButton(onPressed: () => activateCommunityMapFeature(context,
        title: 'Велопарковка', summary: 'Рядом с парком'),
        child: const Text('Парковка')),
      TextButton(onPressed: () => activateCommunityMapFeature(context,
        title: 'Не переходить', summary: '', showDetails: false,
        localPostId: 'https://example.test/invalid'),
        child: const Text('Недействительная ссылка')),
    ])));
    await tester.tap(find.text('Встреча'));
    await tester.pumpAndSettle();
    expect(find.text('Публикация'), findsOneWidget);
    expect(find.text('Выезд клуба'), findsOneWidget);
    final post = tester.element(find.text('Выезд клуба'));
    expect(ModalRoute.of(post)?.settings.name, '/map/fixture-post/meetup-02');
    expect(find.byType(BottomSheet), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Парковка'));
    await tester.pumpAndSettle();
    expect(find.text('Велопарковка'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Недействительная ссылка'));
    await tester.pumpAndSettle();
    expect(find.text('Публикация'), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Встреча'), findsOneWidget);
  });
}
