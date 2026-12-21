# MapLibre branch: Android engineering checkpoint

Base: `ref/v6@ebfb44d896e1ec06fe0624ecfe873e41cff581a3`. `f/gpu` adds the experimental Flutter GPU vector tile implementation, not needed for this Native renderer. Normal Bhikers `main.cljd` opens `/around-me`; previous screen is reachable via «Мой вид карты → Другие инструменты Bhikers». No default application or publishing credentials are changed.

## Exact engines and formats

`maplibre: 0.3.1` was already locked transitively. Now it is a direct dependency with the same archive SHA-256 `89fe424cbe1b844b0ed7647924cc8d25edd06440e17c2df188d2b2a899e719b6`. This Flutter plugin embeds a real Android `MapView` and declares `org.maplibre.gl:android-sdk:12.0.+`. At review Maven Central resolves the range to [12.0.1](https://central.sonatype.com/artifact/org.maplibre.gl/android-sdk/12.0.1); the published AAR SHA-256 is `ca65cd4c9b6dde0a10ef7e8c02eae620cc4965366b849f5d07a32331ff8a91e9`. Its ARM64 library links `libEGL.so` and `libGLESv3.so` (hardware OpenGL ES, not Vulkan). Capture the resolved Maven version from the actual build; rendering/frames require a real device. 0.3.1 requires Dart ≥3.9/Flutter ≥3.35; 0.4.1 requires Dart 3.13/Flutter ≥3.47 and is *not* swapped into this prototype. It is not `flutter_gpu` or a screenshot overlay. On Android the installed SDK supports a fully qualified local `pmtiles://file:///…` vector source ([PMTiles](https://maplibre.org/maplibre-native/android/examples/data/PMTiles/)).

Street basemap: OpenFreeMap/OpenMapTiles data, with OSM credit. Settings let the user hide street names and choose a bike highlight color. The cycling preset is a style in Bhikers, not a licensed commercial cycling tile provider; it highlights `transportation.subclass=cycleway` (and equivalent custom `class=cycleway`), not every street with bike-related OSM tags. The relief preset is visibly unavailable. Cluster taps zoom; native hit tests identify the bound feature; the «Добавить» checkbox toggles saved community routes. Fullscreen drawing saves only to the local profile; it does not publish to the old Vue backend. `getApplicationSupportDirectory` holds test data, never private users' locations. A tiny authored, bounded PMTiles vector archive makes offline integration testable, not a substitute for a complete Chelyabinsk download. It declares z9–14 and includes no remote glyphs or sprites. Point sprites are bundled from the shared UI SVGs (local paths), so offline detail does not require network; offline street names are unavailable in this synthetic sample.

## Map UI and repeatable Android scenes

The map uses the shared reference header, controls, event timeline and bottom tab bar. Timeline entries are the synthetic meetup fixture set; selecting one enables the geographic meetup layer, centers the native camera and opens the same local fixture post used by a marker. News and Search outside map-related actions are visibly disabled. The highlighted native map renderer and local-drawing controls stay independent of the shared UI. The empty/failed fixtures contain no stale timeline entries; retry reads the fixtures again before showing events. Personal styling and sketches are saved per local installation. They are not associated with a signed-in server account and are not shared across devices. The tab «Меню» exposes «Мой вид карты» and the existing Bhikers tools; the release application ID remains `club.bhikers`. Debug/profile use `club.bhikers.maplibrecandidate` so QA can install this beside CoMaps.

`offline` keeps the deterministic synthetic PMTiles matrix. `offline-real` uses the verified `assets/map_parity/basemap/chelyabinsk-central.pmtiles`. This offline vector archive contains 28 OpenFreeMap/OpenMapTiles XYZ tiles at native z9–14, OSM data 2026-12-14. It is 1,039,493 bytes; SHA-256 `97d6a8cbb8583e8217b53ac545e2e7ff090c046e98ebf8d12333b74e0d6dfb36`. WGS84 bounds: 61.380, 55.136, 61.426, 55.184. This covers the 390×844 dp centred scene at native z13 with the default bearing/pitch; low zoom or panning to the edge will reveal the finite coverage. [Source and reproduction](../../tool/map_parity/osm_extract/PROVENANCE.md), [decoded verification](../../tool/map_parity/osm_extract/verification-28.json). Without that file the real scene errors rather than silently showing synthetic geography. Both still use the same synthetic club overlays. When the real archive is bundled, ordinary local basemap settings select it; they do not imply whole-city coverage. Attribution identifies OpenFreeMap/OpenMapTiles and OSM contributors on the real map. The real offline style can show road and place names using the packaged local Noto Sans Regular glyphs (base Latin, Cyrillic and №), from the [pinned OFL-licensed release files](../../tool/map_parity/offline_glyphs/PROVENANCE.md). The runtime stages those files at an app-local file URI. A missing pack falls back to the same map without text (including cluster count labels), never a network font URL. The deterministic synthetic offline test retains the no-label style. Glyph source, coverage, and PBF bitmaps were verified; actual Android label rendering has not run.

## Checking the branch

```
# 1. Data and style smoke (available without building Android)
python assets/map_parity/qa/check.py
dart tool/map_parity/smoke_style.dart
# Rebuild or validate the sample after installing the two pinned dev-only Python
# packages listed in tool/map_parity/make_pmtiles_fixture.py.
python tool/map_parity/make_pmtiles_fixture.py --check
# 2. Run in the inherited Android dev shell, without publishing any tag.
flutter pub get
make locale-gen
make compile
flutter test test/community_map
flutter build apk --debug --target-platform android-arm64
# On an approved Android build runner, build and record a deterministic candidate:
BHIKERS_MAP_SCENE=offline-real bash tool/map_parity/build_candidate.sh maplibre debug
# Or choose cluster, base, routes, or the synthetic offline scene.
```

The snapshot comparison, touch/long frame rate, scale equivalence at matched viewport, native local PMTiles read, link navigation and real Android smoke must be measured independently. A passing Dart style test, parser or PMTiles decode does not prove these. Source names: OpenFreeMap online (no API keys), checked via https://openfreemap.org/quick_start/. Synthetic stores, people, user positions and posts are not fetched from production. Offline public city-map distribution is a separate dataset preparation step; no actual competition to upstream package claims is inferred from this smoke.
