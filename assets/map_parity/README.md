# Тестовые данные карты Челябинска

Source of UI behaviour: [drunkod/bike-app at `90f89dba`](https://github.com/drunkod/bike-app/blob/90f89dba3ad13718119ead3791c0a5c7bbb06164/src/pages/Map.vue#L931-L965), camera [configuration](https://github.com/drunkod/bike-app/blob/90f89dba3ad13718119ead3791c0a5c7bbb06164/webpack.config.js#L256-L261). Only vocabulary, actions and data contracts are carried over, not user records, addresses, tokens, map keys, or production endpoints. Common Flutter/ClojureDart target project: `bhikers_club`.

## Data and rendering contract
- `data/catalog.json` lists the three reference basemaps (stable IDs: `osm`, `cycle`, `topo`) and eleven real enabled category controls in source order. The `referenceId` binds to the old Vue source; do not activate commented-out layers. `userRoutes` corresponds to a visibility checkbox called **Добавить**. Enabling this layer is not the action that draws a line.
- `data/chelyabinsk.geojson` is RFC 7946 GeoJSON, WGS84 positions **[longitude, latitude]**. It contains synthetic points, shared predefined/saved route lines, and a synthetic district polygon; none of these are real meetups, addresses, people or legal boundaries. Stable string IDs; nonempty `layerId`, `title`, `summary`, `appearanceScope:shared`, `synthetic:true` for every entry. `userRoutes` has `purpose` and `frequency` from the catalog. Row identity survives filtering, camera moves and zoom. Geometry is authoritative; screen coordinates are not fixtures.
- `data/personal.geojson` is a private overlay for the demo profile, separate from shared routes. Production must persist drawings by user and must not redistribute another profile’s drawing. `showPersonal` affects only the current projection. Personal map *style* (colour/visibility/labels) is renderer state, never new or mutated GeoJSON.
- `data/scenes.json` defines 11 deterministic views. Every scenario has exact `expected.sourceFeatureIds`, `countByGeometry`, `countByLayer`, `trackIds` (vertex sequences are looked up in the input GeoJSON), and baseline/source requirements. Source counts are distinct from visible screen symbols or clustered points. Compare all three renderers independently at the matched physical area. Missing capture = **not verified**. Do not treat synthetic overlays as proof the real basemap/POI source is populated.
- Default center **lat 55.160026, lon 61.402590**; fixed comparison viewport 390×844 logical pixels at DPR 1; authenticated state may be simulated for drawings; Russian locale, north up. Leaflet zoom convention is **256 CSS px** per world tile at z0. For a renderer with a 512 px world at z0, match the physical extent (`z_native=z_leaflet−1` under identical scale and latitude), not numbers alone. Pixel/dp display scaling, pitch and actual map area can change this: verify exact bounds in each renderer. `cluster` shows three synthetic meetings as one badge at z14, exactly three markers at z16; `card` zooms to z17 with `meetup-02` selected. Use appropriate engine facilities rather than projecting fixed-position badges over the screen.
- `new-route` is an **unsaved** three-vertex draft; it is not part of `userRoutes` until a successful save. Selecting destination and frequency enables save; cancel should leave shared records unchanged. Existing reference watcher behaviour/auth gates should be tested separately, not silently counted as matched. `empty`, `error` and offline-with-previously-downloaded-data are different states.
- External basemap data and local overlays are distinct. An offline scene requires real basemap assets and style resources, not just these tiny fixture files. For CoMaps use compatible regional MWM; for MapLibre a separately supplied PMTiles/style. Never report success with only a world overview or a blank background.

## Flutter integration (both comparison branches)

Add **only** `- assets/map_parity/data/` to existing `flutter: assets:` in each branch. Do not bundle this README, the test programs, or any intermediate downloads. Use the same data/loader on both renderers.

```dart
import 'package:flutter/services.dart';
import 'package:bhikers_club/bhikers_map_parity.dart';

final dataset = await MapParityDataset.load(rootBundle.loadString);
final clusterScene = dataset.inScene('cluster');
final markerSource = MapParityDataset.collection(clusterScene);
final visible = dataset.select(['cycleways', 'meetups'], includePersonal: false);
```

Features expose `id`, `layerId`, `title`, `summary`, `appearanceScope`, `geometryType` and `toGeoJson()`. Map engines consume copies rather than mutating the store. UI can read `dataset.layers`, `dataset.catalogJson()`, `dataset.scenes` and `dataset.centerLonLat`. Don't rebuild or re-read fixture files on each drag frame. `inScene('error')` returns no overlays; show an error state from `dataset.scenes['error']!.dataState`, instead of treating failure as successful empty data. Flutter rootBundle load errors propagate; the caller owns error UI. For release-mode data sources replace demo inputs rather than publishing these fixtures as real club data.

## Verification
```sh
python3 assets/map_parity/qa/check.py
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s assets/map_parity/qa -v
dart assets/map_parity/qa/dart_smoke.dart
```

The Python checks need no packages or network; the Dart smoke requires a Dart SDK and no Flutter packages. None of these replace the Android frame-time run or approval of real UI screenshots.

### Public source check (separate from synthetic fixtures)
`python3 assets/map_parity/qa/check_public_osm.py --online` sends **one small** public OSM API bbox GET. Reports counts only, never raw XML, IDs or contributor data. Not a data source for runtime or bulk downloading. Checked 2026-12-21 18:55:23 UTC: [city centre sample](https://api.openstreetmap.org/api/0.6/map?bbox=61.4000%2C55.1585%2C61.4050%2C55.1615) **121** ways tagged `highway`, **35** ways tagged `building` other than `no`, **0** ways tagged specifically `highway=cycleway`. A way can be a segment rather than a whole road; cycle lanes on ordinary roads may use other tags; this tiny sample is not city-wide completeness. © OpenStreetMap contributors (ODbL). [Licence](https://www.openstreetmap.org/copyright). To establish app coverage separately capture the same viewport with the *basemap only*, note provider/region version, online or downloaded/offline, loaded buildings/streets/labels, and any rendering gaps.
