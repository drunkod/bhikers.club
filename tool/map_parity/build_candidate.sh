#!/usr/bin/env bash
# For an approved Android build runner with a provisioned SDK, not for production publication.
set -euo pipefail
engine=${1:-}; mode=${2:-debug}
case "$engine:$mode" in comaps:debug|maplibre:debug|comaps:profile|maplibre:profile) ;; *) echo 'Usage: build_candidate.sh {comaps|maplibre} [debug|profile]' >&2; exit 64;; esac
for tool in git java clojure flutter dart python3; do command -v "$tool" >/dev/null || { echo "Missing tool: $tool" >&2; exit 69; }; done
test -n "${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}" || { echo "Android SDK is not configured" >&2; exit 69; }
root=$(git rev-parse --show-toplevel); cd "$root"
sha=$(git rev-parse --verify HEAD)
# Informational check only. An offline build or a release-index outage stays usable.
if [[ "${BHIKERS_SKIP_VERSION_CHECK:-0}" != 1 ]]; then
  mkdir -p build/map-parity-artifacts
  if ! python3 -B tool/map_parity/check_toolchain.py "$engine" >build/map-parity-artifacts/toolchain-versions.json; then
    echo 'Could not produce official release comparison; continuing with branch pins' >&2
    rm -f build/map-parity-artifacts/toolchain-versions.json
  fi
fi
test -f lib/main.dart && test -f assets/map_parity/data/scenes.json
case "$engine" in
  comaps) test -f lib/community_map/comaps_community_map.dart; python3 tool/map_parity/stage_comaps.py; python3 tool/map_parity/stage_comaps.py --check
    if grep -q '^export LIBS_VERSION ?=' Makefile; then LIBS_VERSION=$(sed -n 's/^export LIBS_VERSION ?= //p' Makefile); export LIBS_VERSION; fi;;
  maplibre) test -d lib/maplibre_driver;;
esac
# Identical fixtures can also be opened directly on an approved Android runner.
scene=${BHIKERS_MAP_SCENE:-}
scene_args=()
tag=""
if [[ -n "$scene" ]]; then
  case "$scene" in base|menu|cluster|unclustered|card|routes|new-route|personal|empty|offline|offline-real|error) ;; *) echo "Unknown parity scene: $scene" >&2; exit 64;; esac
  if [[ "$scene" == offline-real ]]; then
    [[ "$engine" == maplibre ]] && test -s assets/map_parity/basemap/chelyabinsk-central.pmtiles || {
      echo 'offline-real requires staging the verified OpenFreeMap extract in the MapLibre branch' >&2
      exit 66
    }
  fi
  scene_args+=("--dart-define=BHIKERS_MAP_SCENE=$scene")
  tag="-$scene"
fi
flutter --suppress-analytics pub get --enforce-lockfile
clojure -M:cljd compile
test -s lib/cljd-out/club/bhikers/main.dart
python3 -B assets/map_parity/qa/check.py
dart assets/map_parity/qa/dart_smoke.dart
flutter --suppress-analytics test --no-pub test/community_map
# Use the actual Bhikers entrypoint, Android debug signing, no release keys, no tag, no publish.
flutter --suppress-analytics build apk "--$mode" --no-pub --target lib/main.dart --target-platform android-arm64 "--dart-define=GIT_COMMIT=$sha" "${scene_args[@]}"
out=build/map-parity-artifacts
mkdir -p "$out"
dst="$out/bhikers-$engine-${sha:0:12}-$mode$tag.apk"
cp "build/app/outputs/flutter-apk/app-$mode.apk" "$dst"
python3 - "$dst" "$sha" "$engine" "$mode" "$scene" <<'PY'
from pathlib import Path
import hashlib, json, sys, zipfile
path, sha, engine, mode, scene = Path(sys.argv[1]), *sys.argv[2:]
with zipfile.ZipFile(path) as apk:
    names=apk.namelist()
    assert 'AndroidManifest.xml' in names and 'classes.dex' in names
    assert any(n.startswith('lib/arm64-v8a/') and n.endswith('.so') for n in names)
    assert 'assets/flutter_assets/assets/map_parity/data/scenes.json' in names
    if scene == 'offline-real':
        assert 'assets/flutter_assets/assets/map_parity/basemap/chelyabinsk-central.pmtiles' in names
with path.open('rb') as f: digest=hashlib.file_digest(f,'sha256').hexdigest()
result={'sha':sha,'engine':engine,'mode':mode,'scene':scene or 'normal','artifact':path.name,'bytes':path.stat().st_size,'sha256':digest,'device_smoke':'NOT_RUN','frame_timing':'NOT_RUN'}
path.with_suffix('.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result))
PY
