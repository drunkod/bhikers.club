import unittest
import xml.etree.ElementTree as ET
from check_toolchain import android_releases, greatest, stable_flutter, version_key

class ToolchainTests(unittest.TestCase):
    def test_numeric_only(self):
        self.assertEqual(greatest(['12.0.1','13.8.0','13.10.0','2026.11.2-globe','99.0.0-rc1']), '13.10.0')
        self.assertFalse(version_key('36.0.0-beta'))
    def test_flutter_channel(self):
        feed={'current_release':{'stable':'sha1','beta':'sha2'}, 'releases':[
            {'hash':'sha2','channel':'beta','version':'100.0.0-pre'},
            {'hash':'sha1','channel':'stable','version':'3.50.3'}]}
        self.assertEqual(stable_flutter(feed)['version'],'3.50.3')
    def test_android_stable_and_not_obsolete(self):
        xml="""<repository><remotePackage path="platforms;android-36"><channelRef ref="channel-0"/></remotePackage>
          <remotePackage path="platforms;android-99"><channelRef ref="channel-1"/></remotePackage>
          <remotePackage path="platforms;android-88" obsolete="true"/>
          <remotePackage path="ndk;28.2.13676358"/><remotePackage path="ndk;99.0.0"><channelRef ref="channel-3"/></remotePackage>
          </repository>"""
        self.assertEqual(android_releases(ET.fromstring(xml)),{'latestSdk':36,'latestNdk':'28.2.13676358'})

if __name__ == '__main__':
    unittest.main()
