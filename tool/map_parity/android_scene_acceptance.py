"""Generate the shared 11-scene QA matrix or capture one isolated fixture frame.

No install, app data changes, gestures, production app reads, or build. Capture
only an approved disposable Android emulator with the future QA-only package
and a current app-generated fixture-ready marker. A capture is not a pass.
"""
from collections import Counter
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ENGINES = ("comaps", "maplibre")
PACKAGES = {"comaps": "club.bhikers.comapsfixture",
            "maplibre": "club.bhikers.maplibrefixture"}
SCENES = ("base","menu","cluster","unclustered","card","routes","new-route","personal","empty","offline","error")
COMAPS_UNSUPPORTED = {"base","menu","cluster","unclustered","card","routes","new-route","personal","offline"}
ACTIONS = {
    "base": "Render district polygon and inspect map camera",
    "menu": "Open layer menu; verify all eleven layer controls and actual availability",
    "cluster": "Measure one native cluster badge (3); verify no independent point markers",
    "unclustered": "Measure three separate native points and no cluster badges",
    "card": "Select exact meetup-02 marker; verify linked local card/post and no external navigation",
    "routes": "Verify all four route lines preserve vertex order and track on pan/zoom",
    "new-route": "Enter draw mode; use declared three WGS84 draft vertices, open route form, cancel and verify saved routes unchanged",
    "personal": "Render only expected fixture private drawing; verify shared route unchanged and private isolation",
    "empty": "Verify no overlay records, basemap still renders, empty status shown",
    "offline": "Use real local area and verify offline label plus expected geographic overlay sources",
    "error": "Verify error notice and Retry; no overlays during error, retry restores expected state",
}

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def load_plan(data):
    files = ("catalog.json","chelyabinsk.geojson","personal.geojson","scenes.json")
    catalog, common, personal, matrix = (json.loads((data / n).read_text()) for n in files)
    assert tuple(s["id"] for s in matrix["scenes"]) == SCENES
    objects = {f["id"]: f for f in common["features"] + personal["features"]}
    rows = []
    for s in matrix["scenes"]:
        e = s["expected"]
        f = [objects[id] for id in e["sourceFeatureIds"]]
        assert dict(Counter(x["geometry"]["type"] for x in f)) == e["countByGeometry"]
        assert dict(Counter(x["properties"]["layerId"] for x in f)) == e["countByLayer"]
        for engine in ENGINES:
            rows.append({"engine":engine, "scene":s["id"], "expectedAppId":PACKAGES[engine],
                         "buildDefine":f"BHIKERS_MAP_SCENE={s['id']}",
                         "camera":{"centerLonLat":matrix["center"], "leafletZoom":s["leafletZoom"],
                                   "nativeMapLibreZoom":s["leafletZoom"]-1, "bearing":matrix["bearing"],"pitch":matrix["pitch"]},
                         "viewport":matrix["viewport"], "expected":e,
                         "featureGeometry":{x["id"]:x["geometry"] for x in f},
                         "featureProperties":{x["id"]:x["properties"] for x in f},
                         "visibleLayerIds":s["visibleLayerIds"], "selectedFeatureId":s.get("selectedFeatureId"),
                         "draftLine":s.get("draftLine"),"draftPurpose":s.get("purpose"),"draftFrequency":s.get("frequency"),
                         "showPersonal":s["showPersonal"],"dataState":s["dataState"],
                         "clusterMemberIds":s.get("expectedClusterMemberIds"),
                         "requiresInteraction":s.get("openControl"), "manualAction":ACTIONS[s["id"]],
                         "knownGap":("native projected overlays absent in pinned AGUS 0.1.17" if engine=="comaps" and s["id"] in COMAPS_UNSUPPORTED
                                     else "offline define selects synthetic PMTiles; use additional offline-real for actual basemap" if engine=="maplibre" and s["id"]=="offline"
                                     else "scene control metadata needs native UI interaction" if engine=="maplibre" and s["id"] in {"menu","card","new-route"}
                                     else None),
                         "acceptance":"NOT_RUN"})
    return {"contractSha256":{n:sha(data/n) for n in files},
            "sourceSummary":{"layers":len(catalog["layers"]),"shared":len(common["features"]),"private":len(personal["features"])},
            "rows":rows}

def adb(serial,*args):
    return subprocess.check_output(["adb","-s",serial,*args], timeout=15)

def capture(args):
    if not re.fullmatch(r"emulator-[0-9]+", args.serial):
        raise SystemExit("Capture requires an explicitly chosen disposable emulator serial; physical phones are excluded")
    package = PACKAGES[args.engine]
    receipt=json.loads(args.receipt.read_text())
    # The future QA build should emit a signed/hashed receipt with the isolated
    # package and exact compile or runtime fixture mode. No ordinary candidate
    # fixture APK has such a package as of 2026-12-23.
    if receipt.get("package") != package or receipt.get("scene") not in (args.scene,"runtime-selector"):
        raise SystemExit("Receipt is not for the isolated fixture package and scene")
    if sha(args.apk) != receipt.get("sha256"):
        raise SystemExit("APK does not match the recorded fixture receipt")
    if adb(args.serial,"get-state").strip()!=b"device":
        raise SystemExit("Emulator unavailable")
    top=adb(args.serial,"shell","dumpsys","activity","activities").decode(errors="replace")
    if not any(package+"/" in line for line in top.splitlines() if "mResumedActivity:" in line or "topResumedActivity" in line):
        raise SystemExit("Isolated fixture app not foreground")
    pid=adb(args.serial,"shell","pidof",package).decode().strip()
    if not re.fullmatch(r"[0-9]+",pid): raise SystemExit("No unique fixture PID")
    logs=adb(args.serial,"logcat","-d","--pid",pid,"-s","flutter:I").decode(errors="replace")
    # Require exact *last* app-emitted marker, not a previous selected scene.
    markers=re.findall(r"BHIKERS_FIXTURE_READY\s+([^\s]+)\s+([^\s]+)",logs)
    if not markers or markers[-1]!=(args.scene,receipt.get("sha")):
        raise SystemExit("Current foreground process has not emitted the expected exact scene/SHA marker")
    size=adb(args.serial,"shell","wm","size").decode(errors="replace").strip()
    density=adb(args.serial,"shell","wm","density").decode(errors="replace").strip()
    png=adb(args.serial,"exec-out","screencap","-p")
    if not png.startswith(b"\x89PNG\r\n\x1a\n"):raise SystemExit("Invalid screenshot")
    args.out.mkdir(parents=True,exist_ok=False)
    (args.out/"frame.png").write_bytes(png)
    (args.out/"receipt.json").write_text(json.dumps({"engine":args.engine,"scene":args.scene,
       "sourceSha":receipt["sha"],"apkSha256":receipt["sha256"],"frameSha256":hashlib.sha256(png).hexdigest(),
       "deviceSize":size,"deviceDensity":density,"status":"FRAME_CAPTURED_ONLY",
       "needs":"manual verification of native map source, camera extent, overlays and interaction"},indent=2)+"\n")
    print("FRAME_CAPTURED_ONLY: evaluate against matrix; never count a screenshot as an automatic pass")

def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    sp=p.add_subparsers(dest="action",required=True)
    plan=sp.add_parser("plan"); plan.add_argument("--data",type=Path,required=True)
    cap=sp.add_parser("capture")
    cap.add_argument("--serial",required=True); cap.add_argument("--engine",choices=ENGINES,required=True)
    cap.add_argument("--scene",choices=SCENES+("offline-real",),required=True)
    cap.add_argument("--receipt",type=Path,required=True); cap.add_argument("--apk",type=Path,required=True)
    cap.add_argument("--out",type=Path,required=True)
    a=p.parse_args(argv)
    if a.action=="plan": print(json.dumps(load_plan(a.data),ensure_ascii=False,indent=2))
    else: capture(a)

if __name__=="__main__":main()
