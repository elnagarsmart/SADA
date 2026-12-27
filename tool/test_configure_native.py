import plistlib
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

SCRIPT = Path(__file__).with_name("configure_native.py").resolve()


class NativeConfigurationTest(unittest.TestCase):
    def test_permissions_and_entitlements_are_idempotent(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            manifest = root / "android/app/src/main/AndroidManifest.xml"
            manifest.parent.mkdir(parents=True)
            manifest.write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application /></manifest>', encoding="utf-8")
            for platform in ("ios", "macos"):
                runner = root / platform / "Runner"
                runner.mkdir(parents=True)
                (runner / "Info.plist").write_bytes(plistlib.dumps({}))
            gradle = root / "android/app/build.gradle.kts"
            gradle.write_text("android { compileOptions { } }", encoding="utf-8")
            cmake = root / "windows/CMakeLists.txt"
            cmake.parent.mkdir(parents=True)
            cmake.write_text("project(sada LANGUAGES CXX)", encoding="utf-8")
            entitlement = root / "macos/Runner/Release.entitlements"
            entitlement.write_bytes(plistlib.dumps({}))
            for _ in range(2):
                subprocess.run([sys.executable, str(SCRIPT)], cwd=root, check=True)
            names = [element.attrib.get("{http://schemas.android.com/apk/res/android}name")
                     for element in ET.parse(str(manifest)).getroot().findall("uses-permission")]
            self.assertEqual(names.count("android.permission.RECORD_AUDIO"), 1)
            self.assertEqual(names.count("android.permission.INTERNET"), 1)
            self.assertIn("isCoreLibraryDesugaringEnabled = true", gradle.read_text(encoding="utf-8"))
            self.assertEqual(gradle.read_text(encoding="utf-8").count("coreLibraryDesugaring("), 1)
            self.assertIn("_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS", cmake.read_text(encoding="utf-8"))
            self.assertTrue(plistlib.loads(entitlement.read_bytes())["com.apple.security.device.audio-input"])
            self.assertIn("NSMicrophoneUsageDescription", plistlib.loads((root / "ios/Runner/Info.plist").read_bytes()))


if __name__ == "__main__":
    unittest.main()

