# Android 11-scene acceptance — separate QA, never replace owner apps

Baseline: CoMaps physical candidate fde75a07fda0cf15a377feaf7ac853147ee399e1, MapLibre 398e4b9b8428b45d7c4ad0d5427ee634b23de5dc. CoMaps issue #5 source candidate d8aba4ede777c842750ee5c2b922c8ffd9443c94 adds only compiled atlas repair. These are native basemap candidates; **11-scene renderer parity is not yet accepted**. Issue #6 tracks this gap.

## Verified host evidence (not physical scene acceptance)

Both candidate source stage copies have these identical SHA256s:

| File | SHA256 |
|---|---|
| catalog.json | e9ed9dd77c6c36fb3a66f3433f7b16688aca580f4da2cd354d049ab138ae3313 |
| chelyabinsk.geojson | 134c783845a89e022b491baeab6d81c708c3cb5eaf9d7a498ae40e76657c2ff1 |
| personal.geojson | 88139d87f5eff3d32bda9f7c223c2f8f67fccd5d12f3e19fea9e4d9b764c000a |
| scenes.json | 757d1641b0f9dce8a026ff795edd2b4df897263f2270c346fd5d3c066a9c2644 |
| bhikers_map_parity.dart | 08e879afd25be81e5d68fbf3e76e4a69954a2a90c2b7289728169ad78e985b1d |

Each engine's Python fixture checker reports 11 layers, 13 shared features, 1 private feature, 11 scenarios; 12/12 unittest and pure Dart loader smoke passed. Files preserve exact WGS84 geometry, feature IDs, layer IDs, summaries, appearance scopes and draft/private separation. This is data-level parity only.

Physical images: [CoMaps city](https://raw.githubusercontent.com/drunkod/bhikers.club/a986d0d427a94636329f0ff2cf910c6ae3bddf96/docs/map-parity/evidence/issue-3-v2-prezoom.jpg), [CoMaps street](https://raw.githubusercontent.com/drunkod/bhikers.club/a986d0d427a94636329f0ff2cf910c6ae3bddf96/docs/map-parity/evidence/issue-3-v2-street.jpg), [MapLibre startup](https://raw.githubusercontent.com/drunkod/bhikers.club/ddce1f6562741d0e1de4c8b4302f5ccb6dafcbc3/docs/map-parity/evidence/issue-4-v2-now.jpg), [MapLibre detail](https://raw.githubusercontent.com/drunkod/bhikers.club/ddce1f6562741d0e1de4c8b4302f5ccb6dafcbc3/docs/map-parity/evidence/issue-4-v2-detail.jpg). They are actual map crops with unequal camera/scale and no compiled scene flag. MapLibre default offline startup shows district overlay, but these are **not a matched capture of the base scene**. No exact reference/CoMaps/MapLibre scene triplet or identical viewport receipt exists yet.

## Source capability review

| Scene | CoMaps pinned SDK | MapLibre |
|---|---|---|
| base | basemap; district overlay unsupported | district polygon native source; exact scene capture pending |
| menu | shared chrome; all projected layers disabled | menu manually open; controls change source layers |
| cluster, unclustered | no native feature projection or cluster badges | native source/cluster styling; count and scale pending |
| card | timeline can focus and open linked local post, no true map marker hit | manually select native meetup-02 marker; local route |
| routes | projected lines unsupported | four native GeoJSON route lines; inspect vertex identity and pan/zoom |
| new-route | no projected draft/route tool | actual drawing/form works by interaction, fixture draft metadata not auto-applied |
| personal | no personal projected line | fixture personal line supported; ensure fresh preference isolation |
| empty/error | empty/error notice, timeline hidden, retry path | same; verify actual basemap and no overlays |
| offline | real regional MWM verified on Pixel, no community overlays | compile-time offline scene uses synthetic PMTiles; offline-real separately uses actual pinned local PMTiles |

Neither build should claim feature-equivalence based on host tests or a rendered street map. CoMaps atlas resources (#5) do not provide community overlays.

## Recommended future QA package: one APK per engine

Build-only explicit flag: `BHIKERS_ISOLATED_QA=1` for Gradle debug/profile and matching Dart compile define `BHIKERS_FIXTURE_SELECTOR=true`. Propose an opt-in fixture selector only in those QA builds, not the normal app. Use separate package IDs `club.bhikers.comapsfixture` and `club.bhikers.maplibrefixture`, visibly label them QA Fixture; never install over candidate or production packages. Reject the QA flag for release buildType. Require a disposable emulator (390×844 dp, DPR1), no owner's Pixel. No automatic clearing or migration of existing preferences. Source review before enabling.

The selector should expose only exact scene enum from shared data; on changing the scene re-key/recreate the fixture renderer and camera, reset synthetic transient state, read only bundled fixture records. MapLibre fixture mode must not consume normal preference fields for names, accent, drawings, own or layer state; use clean deterministic in-memory preferences, and never write. CoMaps should report unsupported overlays honestly rather than synthesizing screen-space props. For each scene emit app-generated `BHIKERS_FIXTURE_READY <scene> <exact-source-sha>` only after the actual native map is initialized and scene state applied (not just Flutter widget created). Also report counts and IDs from actual native data sources separately from rendered symbol counts, camera bounds and base archive/provider; a marker is not a pass. Exact 11-mode selection can then be exercised using one QA APK per engine, without 22 rebuilds.

Fallback, test-build-only (when runtime selector not implemented): MapLibre build script already accepts `BHIKERS_MAP_SCENE=<id>` including offline-real; CoMaps Dart reader accepts this compile define but current build script does not forward it. For the latter add a validated scene allowlist and forward `--dart-define=BHIKERS_MAP_SCENE=<id>`, add scene suffix to APK name and exact scene in build receipt. In either engine adopt isolated package ID before any fixture build/installation; all variants separately identified by scene and sha; avoid repeated installation on owner phone. For menu/card/new-route actually interact using visible controls and declared geometry instead of assuming scene metadata drives action.

## Reproducible matrix and capture

Run on host, no device:
```sh
python3 -B tool/map_parity/android_scene_acceptance.py plan --data assets/map_parity/data > scene-plan.json
```
22 rows describe both engines, exact source geometry, expected source and rendered counts, cluster members, draft line/purpose/frequency, manual action, known gap, same camera contract. All initial statuses are NOT_RUN. Compare actual geographical camera extent, not only SDK zoom: MapLibre uses tile-size convention offset -1; CoMaps native viewport/camera must be measured independently. North up, 390×844 dp, DPR1, center [61.40259,55.160026]. Do not use a physical device screenshot scaled to 390 px as proof of same physical map extent.

After a future approved fixture APK has been built and installed on a **disposable emulator**, verify exact APK SHA, separate package receipt and source commit, explicitly open a scenario, then capture:
```sh
python3 -B tool/map_parity/android_scene_acceptance.py capture \
  --serial emulator-5554 --engine maplibre --scene cluster \
  --receipt fixture-receipt.json --apk fixture.apk --out evidence/maplibre-cluster
```
Receipt must include package (isolated ID), sha (exact source), sha256 (APK) and scene (id or runtime-selector). Script requires foreground isolated package plus last process-local fixture-ready marker matching scene and SHA. It never installs, launches, taps, clears data or queries production. A capture creates FRAME_CAPTURED_ONLY evidence (not PASS) with size/density and frame hash. Manually record expected and observed source IDs/counts/geometries, actual native source loaded, camera bounds, rendered symbols, interaction result. Use NOT_IMPLEMENTED for known missing CoMaps overlays; NOT_RUN for no evidence; FAIL for a measured mismatch. No unsupported or missing screenshot can count as a pass.

For offline-real explicitly record 1,039,493-byte regional archive hash 97d6a8cbb8583e8217b53ac545e2e7ff090c046e98ebf8d12333b74e0d6dfb36, loaded actual street/buildings inside geographic coverage; synthetic (2,734-byte) offline scene can test source plumbing only. For CoMaps record real MWM version 260106, regional registration and actual extent.

No device capture, new APK build, or production source change made during this audit.
