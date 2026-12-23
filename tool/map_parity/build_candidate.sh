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
  comaps)
    test -f lib/community_map/comaps_community_map.dart
    parent=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/bhikers-comaps-ci.XXXXXX")
    stage="$parent/candidate"
    python3 tool/map_parity/prepare_comaps.py "$stage"
    export AGUS_MAPS_HOME="$stage/sdk"
    cd "$stage/app"
    # The migration changes dependencies. Resolve the legacy lock once, freeze
    # immediately, and upload the receipt with the APK for review.
    flutter --suppress-analytics pub get
    test -f "$stage/READY.json"; test -f "$AGUS_MAPS_HOME/android/prebuilt/arm64-v8a/libagus_maps_flutter.so"
    ;;
  maplibre) test -d lib/maplibre_driver;;
esac
flutter --suppress-analytics pub get --enforce-lockfile
clojure -M:cljd compile
test -s lib/cljd-out/club/bhikers/main.dart
python3 -B assets/map_parity/qa/check.py
dart assets/map_parity/qa/dart_smoke.dart
flutter --suppress-analytics test --no-pub test/community_map/
# Use the actual Bhikers entrypoint, Android debug signing, no release keys, no tag, no publish.
flutter --suppress-analytics build apk "--$mode" --no-pub --target lib/main.dart --target-platform android-arm64 "--dart-define=GIT_COMMIT=$sha"
out="$root/build/map-parity-artifacts"
mkdir -p "$out"
if [[ "$engine" == comaps ]]; then
  cp pubspec.lock "$out/comaps-resolved-pubspec.lock"
  cp "$stage/READY.json" "$out/comaps-inputs.json"
fi
dst="$out/bhikers-$engine-${sha:0:12}-$mode.apk"
cp "build/app/outputs/flutter-apk/app-$mode.apk" "$dst"
if [[ "$engine" == comaps ]]; then
  sdk_home=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
  aapt=$(find "$sdk_home/build-tools" -type f -name aapt | sort -V | tail -1)
  test -x "$aapt"
  "$aapt" dump badging "$dst" > "$out/comaps-badging.txt"
  grep -q "^package: name='club.bhikers.comapscandidate'" "$out/comaps-badging.txt"
fi
python3 - "$dst" "$sha" "$engine" "$mode" "${stage:-}" <<'PY'
from pathlib import Path
import hashlib, json, sys, zipfile
from urllib.parse import quote
path, sha, engine, mode, stage = Path(sys.argv[1]), *sys.argv[2:]
with zipfile.ZipFile(path) as apk:
    names=apk.namelist()
    assert 'AndroidManifest.xml' in names and 'classes.dex' in names
    if engine == 'comaps':
        assert 'lib/arm64-v8a/libagus_maps_flutter.so' in names
        region=quote('assets/flutter_assets/assets/comaps_parity/Russia_Chelyabinsk Oblast.mwm', safe='/')
        assert region in names and apk.getinfo(region).file_size == 83387864
        assert 'assets/flutter_assets/assets/comaps_data/fonts/unicode_blocks.txt' in names
        expected=json.loads((Path(stage)/'READY.json').read_text())['atlas_files']
        assert len(expected) == 24
        for density in ('mdpi','hdpi','xhdpi','xxhdpi','xxxhdpi','6plus'):
            for theme in ('light','dark'):
                for ext in ('sdf','png'):
                    atlas=f'assets/flutter_assets/assets/comaps_data/symbols/{density}/{theme}/symbols.{ext}'
                    assert atlas in names and apk.getinfo(atlas).file_size > 0, atlas
                    assert hashlib.sha256(apk.read(atlas)).hexdigest() == expected[f'symbols/{density}/{theme}/symbols.{ext}'], atlas
    assert any(n.startswith('lib/arm64-v8a/') and n.endswith('.so') for n in names)
    assert 'assets/flutter_assets/assets/map_parity/data/scenes.json' in names
with path.open('rb') as f: digest=hashlib.file_digest(f,'sha256').hexdigest()
result={'sha':sha,'engine':engine,'mode':mode,'artifact':path.name,'bytes':path.stat().st_size,'sha256':digest,'device_smoke':'NOT_RUN','frame_timing':'NOT_RUN'}
path.with_suffix('.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps(result))
PY
