import copy
import unittest
from check import load, validate, visible_features


class FixtureContract(unittest.TestCase):
    def setUp(self):
        self.catalog, self.common, self.private, self.scene_file = load()
        self.scenes = {s['id']: s for s in self.scene_file['scenes']}

    def check(self):
        validate(self.catalog, self.common, self.private, self.scene_file)

    def test_contract(self):
        self.check()

    def test_lat_lon_swap_is_rejected(self):
        self.common['features'][0]['geometry']['coordinates'].reverse()
        with self.assertRaisesRegex(ValueError, 'axis order'):
            self.check()

    def test_duplicate_ids_rejected(self):
        self.private['features'][0]['id'] = self.common['features'][0]['id']
        with self.assertRaisesRegex(ValueError, 'duplicate'):
            self.check()

    def test_personal_does_not_publish_or_mutate_a_route(self):
        snapshot = copy.deepcopy(self.common)
        personal = visible_features(self.common, self.private, self.scenes['personal'])
        public = visible_features(self.common, self.private, self.scenes['routes'])
        self.assertIn('personal-line-01', [f['id'] for f in personal])
        self.assertNotIn('personal-line-01', [f['id'] for f in public])
        self.assertEqual(self.common, snapshot)

    def test_draw_not_in_saved_routes(self):
        scene = self.scenes['new-route']
        view = visible_features(self.common, self.private, scene)
        self.assertEqual([f['id'] for f in view], ['route-01'])
        self.assertNotEqual(view[0]['geometry']['coordinates'], scene['draftLine'])

    def test_filter_and_cluster_members(self):
        expected = ['meetup-01','meetup-02','meetup-03']
        for name in ('cluster','unclustered'):
            self.assertEqual([f['id'] for f in visible_features(self.common, self.private, self.scenes[name])], expected)
        self.assertGreaterEqual(self.scenes['unclustered']['leafletZoom'], self.catalog['leafletZoom']['disableClusteringAt'])

    def test_empty_error_and_offline(self):
        for name in ('empty','error'):
            self.assertEqual(visible_features(self.common, self.private, self.scenes[name]), [])
        offline = visible_features(self.common,self.private,self.scenes['offline'])
        self.assertEqual([f['id'] for f in offline], ['meetup-01','meetup-02','meetup-03','route-01'])

    def test_renderer_expectations_are_not_silently_invalidated(self):
        self.scenes['cluster']['expected']['countByLayer']['meetups'] = 1
        with self.assertRaisesRegex(ValueError, 'layer counts'):
            self.check()

    def test_select_hidden_feature_rejected(self):
        self.scenes['base']['selectedFeatureId'] = 'personal-line-01'
        with self.assertRaisesRegex(ValueError, 'invisible'):
            self.check()

    def test_unclosed_polygon_rejected(self):
        polygon = next(f for f in self.common['features'] if f['geometry']['type'] == 'Polygon')
        polygon['geometry']['coordinates'][0].pop()
        with self.assertRaisesRegex(ValueError, 'unclosed'):
            self.check()

    def test_unknown_property_rejected(self):
        self.common['features'][0]['properties']['privateContact'] = ''
        with self.assertRaisesRegex(ValueError, 'unexpected property'):
            self.check()

class PublicCoverage(unittest.TestCase):
    def test_counts_only_ways_and_does_not_export_identities(self):
        from check_public_osm import counts
        self.assertEqual(counts(b'<osm><node id="9"/><way id="1"><tag k="highway" v="cycleway"/></way><way id="2"><tag k="building" v="yes"/></way><way><tag k="building" v="no"/></way></osm>'),
                         {'highwayWays':1,'buildingWays':1,'cyclewayWays':1})

if __name__ == '__main__':
    unittest.main()
