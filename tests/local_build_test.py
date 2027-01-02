"""Host-only checks. No signing identity, HDC, network, or SDK required."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("pocket_build", root / "scripts/local-build.py")
builder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(builder)


class IsolatedBuild(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)

    def test_customization_is_local(self):
        files = ["AppScope/app.json5", "AppScope/resources/base/element/string.json", "build-profile.json5"]
        before = [(root / f).read_bytes() for f in files]
        app = builder.prepare(self.work, "示例工作台", "com.example.qa", None)
        self.assertEqual(app["bundleName"], "com.example.qa")
        self.assertEqual(json.loads((self.work/files[0]).read_text())["app"], app)
        labels = json.loads((self.work/files[1]).read_text())["string"]
        self.assertIn({"name":"app_name","value":"示例工作台"}, labels)
        profile = json.loads((self.work/files[2]).read_text())["app"]
        self.assertEqual(profile["signingConfigs"], [])
        self.assertTrue(all("signingConfig" not in product for product in profile["products"]))
        self.assertEqual([(root / f).read_bytes() for f in files], before)

    def test_in_repo_signing_rejected(self):
        with self.assertRaisesRegex(SystemExit, "outside"):
            builder.prepare(self.work, None, None, str(root / "build-profile.json5"))

    def test_invalid_bundle_rejected(self):
        with self.assertRaisesRegex(SystemExit, "bundle"):
            builder.prepare(self.work, None, "not a bundle", None)


if __name__ == "__main__":
    unittest.main()
