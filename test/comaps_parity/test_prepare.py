"""Small host tests. No network, Flutter installation or live user data."""
import importlib.util
import tempfile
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
if __name__=='__main__': unittest.main()
