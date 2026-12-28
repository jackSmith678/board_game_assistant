import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from verify_bundle import verify


class BundleTest(unittest.TestCase):
    def test_rejects_missing_or_extra_files_and_changed_bytes(self):
        with tempfile.TemporaryDirectory() as root:
            dist = Path(root) / "dist"
            dist.mkdir()
            (dist / "index.html").write_bytes(b"page")
            for bad in ({}, {"index.html": b"page", "stale.js": b"old"},
                        {"index.html": b"bad"}):
                with self.assertRaises(ValueError):
                    verify(dist, bad)
            verify(dist, {"index.html": b"page"})

    def test_compares_android_and_ios_embedded_files(self):
        from verify_bundle import read_assets
        with tempfile.TemporaryDirectory() as root:
            app = Path(root) / "Runner.app"
            web = app / "Frameworks/App.framework/flutter_assets/assets/player_web"
            web.mkdir(parents=True)
            (web / "index.html").write_bytes(b"ok")
            apk = Path(root) / "app.apk"
            with ZipFile(apk, "w") as archive:
                archive.writestr("assets/flutter_assets/assets/player_web/index.html", b"ok")
                archive.writestr("other/file", b"unused")
            for artifact in (app, apk):
                self.assertEqual(read_assets(artifact), {"index.html": b"ok"})

    def test_no_games_bundled(self):
        from verify_bundle import verify_no_examples
        with tempfile.TemporaryDirectory() as root:
            app = Path(root) / "Runner.app"
            verify_no_examples(app)
            assets = app / "Frameworks/App.framework/flutter_assets/assets/examples"
            assets.mkdir(parents=True)
            (assets / "game.zip").write_bytes(b"zip")
            with self.assertRaises(ValueError):
                verify_no_examples(app)
