#!/usr/bin/env python3
"""Use temporary test files. No customer screenshots are required."""
from pathlib import Path
import runpy
import tempfile
import unittest

from PIL import Image

check = runpy.run_path(str(Path(__file__).with_name("check-store-screenshots.py")))


class StoreScreenshotChecks(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)

    def test_scoped_plan_and_missing_localizations(self):
        self.assertEqual(len(check["check_folder"](self.root)[1]), 2)
        for language in ("en-US", "de-DE"):
            folder = self.root / language / "1206x2622"
            folder.mkdir(parents=True)
            Image.new("RGB", (1206, 2622)).save(folder / "01.png")
        self.assertEqual(check["check_folder"](self.root), (2, []))
        self.assertEqual(len(check["check_folder"](self.root, True)[1]), 4)
        (folder / "02.png").symlink_to(folder / "01.png")
        self.assertIn("numbered", check["check_folder"](self.root)[1][0])
        (folder / "02.png").unlink()
        (folder / "01.png").rename(folder / "03.png")
        self.assertIn("numbered", check["check_folder"](self.root)[1][0])

    def test_large_display_notes_and_linked_folders(self):
        inspect = check["check_folder"]
        for language in ("en-US", "de-DE"):
            medium = self.root / language / "1206x2622"
            medium.mkdir(parents=True)
            Image.new("RGB", (1206, 2622)).save(medium / "01.png")
        large = self.root / "en-US" / "1320x2868"
        large.mkdir()
        Image.new("RGB", (1320, 2868)).save(large / "01.jpg")
        notes = []
        self.assertEqual(inspect(self.root, notes=notes), (3, []))
        self.assertEqual(len(notes), 1)
        self.assertIn("de-DE/1320x2868", notes[0])
        (self.root / "de-DE" / "1320x2868").symlink_to(self.root / "missing")
        self.assertIn("linked folder", inspect(self.root)[1][0])
        linked = self.root / "linked"
        linked.symlink_to(self.root)
        self.assertEqual(inspect(linked)[0], 0)
        self.assertIn("original screenshot folder", inspect(linked)[1][0])

    def test_format_dimensions_duplicates_alpha_and_private_metadata(self):
        seen = set()
        size = (2, 4)
        png = self.root / "01.png"
        jpeg = self.root / "02.jpeg"
        inspect = check["check_image"]
        Image.new("RGB", size).save(png)
        self.assertIsNone(inspect(png, size, seen))
        self.assertIn("duplicate", inspect(png, size, seen))
        self.assertIn("dimensions", inspect(png, (4, 2), set()))
        jpeg.write_bytes(png.read_bytes())
        self.assertIn("file type", inspect(jpeg, size, set()))
        Image.new("RGBA", size).save(png)
        self.assertIn("alpha", inspect(png, size, set()))
        Image.new("RGB", size).save(jpeg, exif=Image.Exif())
        self.assertIsNone(inspect(jpeg, size, set()))
        tags = Image.Exif()
        tags[274] = 6
        Image.new("RGB", size).save(jpeg, exif=tags)
        self.assertIn("orientation", inspect(jpeg, size, set()))
        tags = Image.Exif()
        tags[34853] = {1: "N"}
        Image.new("RGB", size).save(jpeg, exif=tags)
        self.assertIn("GPS", inspect(jpeg, size, set()))
        jpeg.write_bytes(b"partial")
        self.assertIn("unreadable", inspect(jpeg, size, set()))


if __name__ == "__main__":
    unittest.main()
