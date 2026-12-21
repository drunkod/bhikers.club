import '../bhikers_map_parity.dart';
import 'community_reference_frame.dart';

/// Deterministic dates for the three synthetic map fixtures (not club data).
final communityFixtureTimelineAnchor = DateTime(2026, 12, 21);

List<CommunityTimelineEntry> communityFixtureTimeline(MapParityDataset data) {
  final dates = {
    'meetup-01': DateTime(2026, 12, 20, 9),
    'meetup-02': DateTime(2026, 12, 21, 10),
    'meetup-03': DateTime(2026, 12, 23, 18, 30),
  };
  return [
    for (final feature in data.select({'meetups'}))
      if (dates[feature.id] case final DateTime date)
        CommunityTimelineEntry(
          id: feature.id,
          title: feature.title,
          date: date,
        ),
  ];
}
