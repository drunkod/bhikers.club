# Common native map chrome

Source of visual labels and interaction: drunkod/bike-app at `90f89dba3ad13718119ead3791c0a5c7bbb06164`:
[map and route form](https://github.com/drunkod/bike-app/blob/90f89dba3ad13718119ead3791c0a5c7bbb06164/src/pages/Map.vue#L54-L93),
[layer controls](https://github.com/drunkod/bike-app/blob/90f89dba3ad13718119ead3791c0a5c7bbb06164/src/pages/Map.vue#L923-L975),
[route creation](https://github.com/drunkod/bike-app/blob/90f89dba3ad13718119ead3791c0a5c7bbb06164/src/pages/Map.vue#L1498-L1574).
The six marker icons are the original SVGs from that revision's src/assets/img.
No remote data, HTML, service credentials or user locations are embedded.

## Integration

Use the same files on both branches. `lib/cljd-out` is generated; this module is
in its own non-generated subdirectory of `lib`. In a .cljd file require
`["package:bhikers_club/community_map/community_map_shell.dart" :as shell]`
and construct `shell/CommunityMapShell` **around the existing, keyed native map**
inside its bounded map area, not as a second map over the first. Disable duplicate
controls supplied by the prior around-me screen. Pass Dart Sets and Functions
across the CLJD boundary (a Clojure persistent set is not a Dart Set).

Parameters: `map`, `selectedBase`, `enabledLayers`, `availableBases`,
`availableLayers`, `onBaseChanged(id)`, `onLayerChanged(id, enabled)`.
Optional `onZoomIn/Out`, `onDrawRoute`, `notice`, `onRetry`.
Keys for bases: `osm, cycle, topo`; these denote visible **preset** names, not a
mandate to use a commercial tile server. Keys for overlays:
`online, meetups, newcomers, parking, workshops, shops, districts, cycleways,
beginner, amateur, userRoutes`. Unsupported options remain visible but disabled.
The controlled host must persist actual successful changes; do not enable a
checkbox without changing the engine layer. Maps without viewport projection or
runtime style must not claim support for those controls.

Call `showCommunityRouteDialog(context)` when the driver has drawn a polyline.
A null result means discard; otherwise attach its `purpose`, `frequency` and
`summary` to the real geometry, then save locally. The checkbox labelled
«Добавить» means visibility of user-submitted routes. It must not start drawing;
the opt-in fullscreen action is separate. Call `activateCommunityMapFeature` after a native marker hit and selection.
For a fixture with a linked post (for example `meetup-02`) pass a known
`localPostId` from the demo dataset. It navigates to a separate, local
`/map/fixture-post/<id>` screen, reflecting the reference's post action
without contacting VK. Pass an ID, not a URL. Never forward a raw third-party
link from injected data. For other markers, pass `showDetails: false` if
the reference only focuses the feature; when true the optional local,
text-only detail sheet is not a map pin.

**Bounds of this component.** This is the map area's shared interface, not the
whole app. Provide tabs/toolbars/feed and camera/projected objects in their own
layers. Use offline and error messages in `notice`, preserve last rendered tiles
when available. Host must supply user-personalized basemap controls and drawing
through the real driver. The Russian labels are the pinned reference locale;
other locales follow after visual acceptance. Flutter dialog styling is an
approximation to the Onsen Android dialog until actual screenshot comparison.

**Run:** `flutter test test/community_map/community_map_shell_test.dart`
with dependencies installed. Visual check requires both real engine entry points at
390×844 dp, identical fixture camera/scale and matched states. A blank rectangle
in widget tests is only a hit-test fixture, not a screenshot of a map.

## Full reference frame and timeline

Wrap the native shell in `CommunityReferenceFrame(map: ...)` under the host's
existing SafeArea, without another AppBar or bottom nav. At 390×844 dp the frame
uses the observed 44dp header, 48dp tabs and 154dp timeline. The layer menu and
zoom controls target the measured 143×438dp and 34×65dp boxes. The map stays live
under the overlay. Use `CommunityReferenceFrame.coveredMapBottomOf(context)`
inside descendant controls if attribution would otherwise sit behind the timeline.

Pass deterministic `timelineEntries: List<CommunityTimelineEntry>` and
`timelineAnchor` from the demo fixture, and route `onTimelineSelected` to true
camera focus/optional post handling only if the engine can actually do it.
Layer filtering should come from the selection state of the driver, not the
appearance of the card. The timeline moves its date window via the side buttons,
top triangle, or horizontal gesture. Drag the handle down to collapse, and tap the
handle (or Map tab) to reopen. The Vue source has handlers for vertical gestures
but does not feed their height into renders at the captured revision, so this is
an intentional accessible collapse/reopen interaction, not a confirmed match to
the old runtime. Simulated weather and external news or search are not built in.

Delegate `onNews`, `onSearch`, `onMenu` to real host views if available.
Unavailable tabs and zoom operations render disabled, not as no-op buttons.
For a driver-specific drawing mode turn off `showTimeline` temporarily to
ensure the map surface receives gestures; do not replace the camera widget.

Run `flutter test test/community_map/` on a configured runner. It checks layout,
selection, date navigation, map touch-through and event linked-post navigation.
