"""Small host tests. No network, Flutter installation or live user data."""
import importlib.util
import tempfile
import struct
import zipfile
import unittest
from pathlib import Path
from unittest.mock import patch
spec=importlib.util.spec_from_file_location('prepare',Path(__file__).resolve().parents[2]/'tool/map_parity/prepare_comaps.py')
module=importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
class PrepareTest(unittest.TestCase):
    def test_existing_export_is_never_modified(self):
        with tempfile.TemporaryDirectory() as d:
            with self.assertRaises(ValueError): module.prepare(Path(d))
    def test_local_wrong_content_is_not_replaced(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'sdk'
            path.write_bytes(b'wrong')
            with self.assertRaises(ValueError): module.obtain(path,'unused',module.SDK_SHA)
            self.assertEqual(path.read_bytes(),b'wrong')
    def test_untrusted_path(self):
        for name in ['../bad','/outside','assets/comaps_data/../../bad',r'a\b']:
            with self.assertRaises(ValueError): module.checked_path(name)
        self.assertEqual(str(module.checked_path(module.NATIVE)),module.NATIVE)
    def test_exact_pins(self):
        self.assertEqual(module.SNAP,260106)
        self.assertEqual(set(module.FILES),{module.REGION,'World','WorldCoasts'})
    def make_atlas_fixture(self, root, omit=None, mismatch=False):
        app = root / 'app'
        data = app / 'assets/comaps_data'
        data.mkdir(parents=True)
        apk = root / 'source.apk'
        sdf = b'<root><file width="8" height="8"><symbol name="airport-s"/><symbol name="current-position"/><symbol name="bookmark-default-m"/></file></root>'
        png = b'\x89PNG\r\n\x1a\n' + struct.pack(">I", 13) + b'IHDR' + struct.pack(">II", 8, 8)
        with zipfile.ZipFile(apk, 'w') as z:
            for name in module.ATLAS_MATCH_FILES:
                (data / name).write_bytes(b'matched')
                z.writestr('assets/' + name, b'wrong' if mismatch and name == 'types.txt' else b'matched')
            for density in module.ATLAS_DENSITIES:
                for theme in module.ATLAS_THEMES:
                    for ext, blob in [('sdf', sdf), ('png', png)]:
                        name = f'symbols/{density}/{theme}/symbols.{ext}'
                        if name != omit: z.writestr('assets/' + name, blob)
            z.writestr('classes.dex', b'unrelated')
        return app, apk
    def test_exact_12_pairs_only(self):
        with tempfile.TemporaryDirectory() as d:
            app, apk = self.make_atlas_fixture(Path(d))
            result = module.extract_symbol_atlases(apk, app)
            self.assertEqual(len(result), 24)
            self.assertFalse((app / 'classes.dex').exists())
            self.assertEqual(len(list((app / 'assets/comaps_data/symbols').rglob('symbols.*'))), 24)
    def test_missing_pair_fails_before_writing(self):
        with tempfile.TemporaryDirectory() as d:
            app, apk = self.make_atlas_fixture(Path(d), omit='symbols/xxhdpi/light/symbols.sdf')
            with self.assertRaises(KeyError): module.extract_symbol_atlases(apk, app)
            self.assertFalse((app / 'assets/comaps_data/symbols').exists())
    def test_mismatched_sdk_style_resource_fails(self):
        with tempfile.TemporaryDirectory() as d:
            app, apk = self.make_atlas_fixture(Path(d), mismatch=True)
            with self.assertRaisesRegex(ValueError, 'types.txt'): module.extract_symbol_atlases(apk, app)
            self.assertFalse((app / 'assets/comaps_data/symbols').exists())
    def test_invalid_symbol_pair_fails(self):
        with self.assertRaises(ValueError):
            module.validate_atlas_pair(b'<root/>',b'not a png')
if __name__=='__main__': unittest.main()
