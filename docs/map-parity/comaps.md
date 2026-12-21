# CoMaps Android candidate

Bhikers' existing Around Me route hosts the shared map shell with the native AgusMap texture. No real location or Overpass call is required for the synthetic scene. The native region is registered after surface creation, not when storage is initialized. Attribution belongs to OpenStreetMap contributors/CoMaps. No backend data is changed.

## Reproduce an isolated arm64 build

The pin is the official Agus v0.1.17 source fd5a795c and [SDK](https://github.com/agus-works/agus-maps-flutter/releases/tag/v0.1.17), with its CoMaps v2026.01.08-11 catalog 260106. The retired v0.0.35 Android prebuilt URL returned HTTP 404. The bridge and native SDK must match. See the saved original at c040986a.

Using Python 3.12+ from the integration checkout:
```sh
python3 tool/map_parity/prepare_comaps.py /tmp/bhikers-comaps-rc
cd /tmp/bhikers-comaps-rc/app
export AGUS_MAPS_HOME="$(cd ../sdk && pwd)"
CI=true nix develop --impure --command make apk-comaps-parity
```
The export includes only tracked code, and substitutes a matched SDK and three maps rather than overwriting old binary assets in the checkout. Pass `--sdk /path/to/agus-maps-sdk-v0.1.17.zip --maps /path/to/offline-maps` to reuse downloads. SDK and each MWM are hashed before use. The region **Russia_Chelyabinsk Oblast** is 83,387,864 bytes; SHA256 83fb1c1d88084952bfedecb65be5346be9528971396f5cea1068a4341c6f65f0. World, WorldCoasts, ICU and all map resources must also match. [Map data](https://www.openstreetmap.org/copyright). Pinned Flutter used by this branch requires Java/Android prerequisites on a normal runner. Run updates with a clean candidate installation so the pinned plugin does not reuse cached resources from a previous SDK version. This is debug/QA only; no signing/publishing action.

## Acceptance gaps

Native pan/pinch, correctly placed city data, warm and offline restart, and physical-device frame timing still need runtime evidence. Missing local region is an explicit notice, never a successful city scene. SDK/ELF and resource checks do **not** substitute for an Android screenshot. The original ClojureDart route is required, not a Flutter-only substitute. Deterministic fixtures drive the camera; unsupported community geo-overlays, clusters, styling and route drawing stay disabled on this API rather than rendering screen-fixed fakes. A later real overlay bridge must supply map coordinates, camera event notifications or native drawing with hit tests. No production data is copied.


### Native first-run checks

1. Open the production Around Me route; one reference header, no duplicated app bar. Wait for surface-ready. The app registers World, WorldCoasts and Chelyabinsk at the same catalog revision; registration failure disables controls and shows an explicit message.
2. Zoom buttons call the native geographic renderer at the physical center of the viewport. The upstream controller's zoomIn/Out methods are stubs and are intentionally not used. Verify focus during zoom and after panning.
3. Three synthetic dated meetups can focus the camera and open local fixture posts **from the timeline**. This is not a map-marker hit test. Check the three dates: 20, 21, 23 December 2026. News/Search are not connected in this branch.
4. Neither the wrapper nor a real community POI overlay exposes interactive rendering of these features yet. Do not equate opening a local post with rendering a marker, styling roads or implementing clusters. Native accessibility, visible layer parity, cold/warm offline and physical device frame timing still require device verification.

Android tools match the [official tagged example](https://github.com/agus-works/agus-maps-flutter/blob/fd5a795ce1435eb8a6a91ff6f47886ebe9cf7d3b/example/android/settings.gradle.kts), AGP 8.11.1, Kotlin 2.2.20, [Gradle 8.14](https://gradle.org/release-checksums/#8.14), Java 17. Debug runner retains the resolved dependency lock with its build; the legacy lock was not regenerated in cloud.


Debug/profile candidate application ID: `club.bhikers.comapscandidate`, launcher label “Bhikers · CoMaps”. It does not update or read the installed production app (`club.bhikers`). The CI gate reads the actual compiled Android manifest via aapt before retaining the APK. For this clean sample, do not move existing app data.


For QA, `--dart-define=BHIKERS_MAP_SCENE=empty` or `error` must not display fixture events; the error scenario's retry re-reads the bundled dataset, not a production service. `offline` uses the shipped MWM, not a cached remote tile. These are deterministic fixture states; a real-airplane-mode check remains distinct.
