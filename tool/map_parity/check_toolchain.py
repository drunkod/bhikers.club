#!/usr/bin/env python3
"""Read official release indexes. No SDK process, installs, pin changes, Git or CI."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import json
from pathlib import Path
import re
from urllib.request import Request, urlopen
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
FLUTTER = 'https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json'
GRADLE = 'https://services.gradle.org/versions/current'
AGP = 'https://dl.google.com/dl/android/maven2/com/android/tools/build/gradle/maven-metadata.xml'
ANDROID = 'https://dl.google.com/android/repository/repository2-1.xml'
MAVEN = 'https://repo.maven.apache.org/maven2'
JDK = 'https://api.adoptium.net/v3/info/available_releases'
GITHUB = 'https://api.github.com/repos'
PUB = 'https://pub.dev/api/packages'
PINNED = '3.38.3'  # Matches the inert build template; change together after acceptance.
AGUS_STABLE = '0.1.17'  # Declaration, not inferred from the numeric package head.

def fetch(url, parse_json=True):
    with urlopen(Request(url, headers={'User-Agent':'bhikers-audit/1', 'Accept':'*/*'}), timeout=12) as res:
        data = res.read(7_500_001)
    if len(data) > 7_500_000:
        raise ValueError('release index too large')
    return json.loads(data) if parse_json else ET.fromstring(data)

def version_key(v):
    match = re.fullmatch(r'v?(\d+(?:\.\d+){1,2})', v)
    return tuple(map(int, match[1].split('.'))) if match else ()

def greatest(versions):
    return max((it for it in versions if version_key(it)), key=version_key)

def stable_flutter(data):
    sha = data['current_release']['stable']
    return next(row for row in data['releases'] if row['channel'] == 'stable' and row['hash'] == sha)

def package(pkg):
    docs = fetch(f'{PUB}/{pkg}')
    observed = greatest(row['version'] for row in docs['versions'] if not row.get('retracted'))
    rel = next(row for row in docs['versions'] if row['version'] == observed)
    return observed, rel['pubspec'].get('environment', {})

def maven_versions(url):
    values = [e.text for e in fetch(url, False).findall('./versioning/versions/version') if e.text]
    return greatest(values)

def android_releases(tree):
    found = {}
    for p in tree.iter():
        if p.tag.rsplit('}', 1)[-1] != 'remotePackage' or p.get('obsolete') == 'true':
            continue
        path = p.get('path', '')
        channel = next((e.get('ref') for e in p if e.tag.rsplit('}',1)[-1] == 'channelRef'), 'channel-0')
        if channel != 'channel-0':
            continue
        for kind, regexp in [('sdk','platforms;android-(\\d+)'),('ndk','ndk;(\\d+\\.\\d+\\.\\d+)')]:
            m = re.fullmatch(regexp, path)
            if m:
                found.setdefault(kind, []).append(m[1])
    return {'latestSdk':max(map(int, found['sdk'])), 'latestNdk':greatest(found['ndk'])}

def read_pin(rel, rx):
    m = re.search(rx, (ROOT/rel).read_text(encoding='utf-8'), re.M)
    return m[1] if m else 'see branch declaration'

def local_pins(engine):
    return {
        'flutter':PINNED,'dart':'3.10.1','jdkCompile':17,'clojureCli':'1.12.3.1577',
        'gradle':read_pin('android/gradle/wrapper/gradle-wrapper.properties',r'gradle-([\d.]+)-(?:bin|all)\.zip'),
        'agp':read_pin('android/settings.gradle',r'com\.android\.application" version "([\d.]+)"'),
        'kotlin':read_pin('android/settings.gradle',r'org\.jetbrains\.kotlin\.android" version "([\d.]+)"'),
        'androidSdkCompile':36, 'ndk':'27.0.12077973' if engine=='comaps' else '28.2.13676358',
        'clojureDart':read_pin('deps.edn',r':sha "([a-f0-9]{40})"'),
        'maplibre':read_pin('pubspec.yaml',r'^  maplibre:\s+([^\n]+)') if engine=='maplibre' else None,
        'flutter_map_maplibre':read_pin('pubspec.yaml',r'^  flutter_map_maplibre:\s+([^\n]+)') if engine=='maplibre' else None,
        'maplibreNativeDeclared':'12.0.+' if engine=='maplibre' else None,
        'agusMapsFlutter':AGUS_STABLE if engine=='comaps' else None,
        'coMapsEngine':'080643d8487b0d601c2c07b0ee2e4740a2e30b74' if engine=='comaps' else None,
    }

def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('engine', choices=['comaps','maplibre'])
    a = cli.parse_args()
    kotlin = f'{MAVEN}/org/jetbrains/kotlin/kotlin-gradle-plugin/maven-metadata.xml'
    native = f'{MAVEN}/org/maplibre/gl/android-sdk/maven-metadata.xml'
    apps = 'https://f-droid.org/api/v1/packages/app.comaps.fdroid'
    clojure_cli = f'{GITHUB}/clojure/brew-install/releases/latest'
    cljd = f'{GITHUB}/Tensegritics/ClojureDart/commits?per_page=1'
    def flutter():
        row = stable_flutter(fetch(FLUTTER))
        return {k:row[k] for k in ('version','dart_sdk_version','release_date','hash','sha256')}
    def comaps_app():
        listing = fetch(apps)
        suggested = str(listing['suggestedVersionCode'])
        row = next(item for item in listing['packages'] if str(item['versionCode']) == suggested)
        return {'tag':row['versionName'],'note':'Standalone app tag, NOT the engine pin of Agus'}

    jobs = {
        'flutter':(FLUTTER,flutter), 'gradle':(GRADLE,lambda:fetch(GRADLE)['version']),
        'agp':(AGP,lambda:maven_versions(AGP)), 'kotlin':(kotlin,lambda:maven_versions(kotlin)),
        'android':(ANDROID,lambda:android_releases(fetch(ANDROID,False))),
        'jdk':(JDK,lambda:fetch(JDK)['most_recent_lts']),
        'clojureCli':(clojure_cli,lambda:fetch(clojure_cli)['tag_name']),
        'clojureDart':(cljd,lambda:{'upstreamHeadOnly':fetch(cljd)[0]['sha'],'note':'Not a recommendation or stable release'}),
    }
    if a.engine=='maplibre':
        for name in ('maplibre','flutter_map_maplibre'):
            jobs[name]=(f'{PUB}/{name}',lambda name=name:package(name))
        jobs['maplibreNative']=(native,lambda:maven_versions(native))
    else:
        jobs['agusMapsFlutter']=(f'{PUB}/agus_maps_flutter',lambda:{
            'declaredStable':AGUS_STABLE,
            'numericPackageHead':package('agus_maps_flutter')[0],
            'stableDeclaration':'https://github.com/agus-works/agus-maps-flutter/blob/main/README.md',
            'note':'Check stable declaration and matching SDK, engine and MWM assets before considering a newer pin',
        })
        jobs['coMapsApp']=(apps,comaps_app)
    def query(kv):
        name,(source,call)=kv
        try:
            return name,{'source':source,'value':call(),'status':'observed'}
        except (OSError,ValueError,TypeError,KeyError,StopIteration,IndexError) as error:
            return name,{'source':source,'status':'unavailable','error':type(error).__name__}
    with ThreadPoolExecutor(max_workers=8) as pool:
        observed=dict(pool.map(query,jobs.items()))
    print(json.dumps({'checkedUTC':datetime.now(timezone.utc).isoformat(),'engine':a.engine,
        'pins':local_pins(a.engine), 'observed':observed,
        'policy':'Report only; review as a compatibility group and run lockfile + real Android smoke before updating.'},
        ensure_ascii=False,indent=2))

if __name__ == '__main__':
    main()
