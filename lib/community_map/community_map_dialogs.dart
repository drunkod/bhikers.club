import 'package:flutter/material.dart';

const routePurposes = {
  'study': 'На учебу', 'work': 'На работу', 'shop': 'В магазин', 'park': 'В парк',
  'cinema': 'В кино', 'walk': 'На прогулку', 'forest': 'В лесной бор',
  'beach': 'На пляж', 'training': 'На тренировку', 'other': 'Другое',
};
const routeFrequencies = {
  'everyday': 'Каждый день', 'week': 'Пару раз в неделю',
  'weekend': 'Каждые выходные', 'month': 'Пару раз в месяц',
};

class CommunityRouteDescription {
  const CommunityRouteDescription(this.purpose, this.frequency);
  final String purpose, frequency;
  String get summary => '${routeFrequencies[frequency]} я катаюсь '
      '${routePurposes[purpose]?.toLowerCase()} по любимому городскому маршруту.';
}

/// Call on completion of a real user-drawn polyline, NOT when the visibility
/// checkbox is toggled. Returns null for cancel/back/barrier. The host owns the
/// draft geometry and saves/discards it according to the returned result.
Future<CommunityRouteDescription?> showCommunityRouteDialog(BuildContext context) {
  String? purpose, frequency;
  return showDialog<CommunityRouteDescription>(
    context: context,
    builder: (context) => StatefulBuilder(builder: (context, update) {
      final result = purpose == null || frequency == null
        ? null : CommunityRouteDescription(purpose!, frequency!);
      return AlertDialog(
        title: const Text('Опишите городской маршрут'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(purpose == null ? 'Выберите пункт куда катаетесь (направление, цель)'
              : frequency == null ? 'Выберите пункт как часто катаетесь (регулярность)'
              : 'Нажмите сохранить или отменить для удаления нарисованного маршрута',
              textAlign: TextAlign.center),
          _Choice(label: 'Выберите куда', value: purpose, values: routePurposes,
            onChanged: (v) => update(() => purpose = v)),
          _Choice(label: 'Выберите как часто', value: frequency, values: routeFrequencies,
            onChanged: (v) => update(() => frequency = v)),
          if (result != null) Text(result.summary),
        ]),
        actions: [
          TextButton(onPressed: result == null ? null : () => Navigator.pop(context, result),
            child: const Text('Сохранить')),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')),
        ],
      );
    }),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.value, required this.values, required this.onChanged});
  final String label;
  final String? value;
  final Map<String, String> values;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButton<String>(
    isExpanded: true, hint: Text(label), value: value, onChanged: onChanged,
    items: [for (final e in values.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
  );
}

/// Handles a real marker hit after the driver has focused the feature and
/// updated any linked timeline selection. A local fixture post is navigation,
/// never a generic details sheet or an external URL.
///
/// [localPostId] must come from the trusted demo dataset (such as meetup-02),
/// not from a raw OSM/VK URL or user input. An invalid ID cannot navigate.
Future<void> activateCommunityMapFeature(
  BuildContext context, {
  required String title,
  required String summary,
  String? localPostId,
  bool showDetails = true,
}) async {
  if (localPostId != null && _fixturePostId.hasMatch(localPostId)) {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/map/fixture-post/$localPostId'),
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Публикация')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              if (summary.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(summary),
              ],
            ],
          ),
        ),
      ),
    );
  } else if (showDetails) {
    await showCommunityFeatureCard(context, title: title, summary: summary);
  }
}

final _fixturePostId = RegExp(r'^[a-z0-9][a-z0-9-]{0,62}$');

/// Local, text-only detail view. Open from an engine hit-test, not a
/// screen-positioned marker. The host owns any focus or timeline selection.
Future<void> showCommunityFeatureCard(BuildContext context, {
  required String title, required String summary,
}) => showModalBottomSheet<void>(context: context, useSafeArea: true,
    builder: (context) => SingleChildScrollView(padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
            IconButton(tooltip: 'Закрыть', icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context)),
          ]),
          if (summary.isNotEmpty) Text(summary),
        ],
      ),
    ));
