"""One bounded read of public OSM map data, never mixed with QA fixtures."""
import argparse
import collections
import datetime
import json
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

# ~320 m across, city centre, always the same small footprint. No tracking,
# uploads, credentials, per-feature IDs, contributor fields or raw responses.
BBOX = '61.4000,55.1585,61.4050,55.1615'
URL = 'https://api.openstreetmap.org/api/0.6/map?' + urllib.parse.urlencode({'bbox': BBOX})
MAX_RESPONSE = 5 * 1024 * 1024


def counts(xml):
    root = ET.fromstring(xml)
    if root.tag != 'osm':
        raise ValueError('not an OSM map extract')
    out = collections.Counter()
    for element in root:
        if element.tag != 'way':
            continue
        tags = {t.get('k'): t.get('v') for t in element.findall('tag')}
        if 'highway' in tags:
            out['highwayWays'] += 1
        if 'building' in tags and tags['building'] != 'no':
            out['buildingWays'] += 1
        if tags.get('highway') == 'cycleway':
            out['cyclewayWays'] += 1
    return {k: out[k] for k in ('highwayWays', 'buildingWays', 'cyclewayWays')}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--online', action='store_true', required=True,
                        help='issue one read-only HTTPS GET; never called by automated fixture tests')
    parser.parse_args()
    req = urllib.request.Request(URL, headers={'User-Agent':'BhikersMapParityResearch/1.0',
                                               'Accept':'application/xml'})
    with urllib.request.urlopen(req, timeout=30) as resp:
        body = resp.read(MAX_RESPONSE + 1)
    if len(body) > MAX_RESPONSE:
        raise ValueError('response exceeds 5 MiB cap')
    observed = counts(body)
    print(json.dumps({'checkedAtUtc':datetime.datetime.now(datetime.timezone.utc).isoformat(),
                      'bboxWestSouthEastNorth':BBOX, 'source':URL, 'counts':observed,
                      'attribution':'© OpenStreetMap contributors; ODbL.',
                      'meaning':'Snapshot of centre sample only. Not basemap/SDK rendering or offline availability.'},
                     indent=2))
    if not (observed['highwayWays'] and observed['buildingWays']):
        raise SystemExit('Sample inconclusive: no named class of roads or buildings')


if __name__ == '__main__':
    main()
