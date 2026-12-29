#!/usr/bin/env python3
"""Check private Wanderful screenshot folders locally. Never modifies or uploads images."""
import argparse
from pathlib import Path
import re
import warnings


def check_image(path, size, seen):
    from PIL import Image, UnidentifiedImageError
    import hashlib

    expected = "PNG" if path.suffix.lower() == ".png" else "JPEG"
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            with Image.open(path, formats=("JPEG", "PNG")) as source:
                if source.format != expected or source.size != size:
                    return "check file type and pixel dimensions"
                if source.mode != "RGB" or source.has_transparency_data:
                    return "use an opaque RGB image without an alpha channel"
                if getattr(source, "n_frames", 1) != 1:
                    return "use a single static image"
                source.load()
                exif = source.getexif()
                if 34853 in exif or any(k.lower().endswith("xmp") for k in source.info):
                    return "check and remove GPS or XMP metadata"
                if exif.get(274, 1) != 1:
                    return "check EXIF orientation"
                digest = hashlib.sha256(source.tobytes()).digest()
                if digest in seen:
                    return "duplicate image in this set"
                seen.add(digest)
    except (OSError, ValueError, SyntaxError, UnidentifiedImageError,
            Image.DecompressionBombError, Image.DecompressionBombWarning):
        return "unreadable image"
    return None


def check_folder(root, full_plan=False, *, notes=None):
    failures = []
    count = 0
    if root.is_symlink():
        return 0, ["choose the original screenshot folder instead of a link"]
    for locale in ("en-US", "de-DE"):
        for size in ((1206, 2622), (1320, 2868)):
            label = f"{locale}/{size[0]}x{size[1]}"
            folder = root / label
            if (root / locale).is_symlink() or folder.is_symlink():
                failures.append(f"{label} linked folder")
                continue
            if not full_plan and size[0] == 1320 and not folder.exists():
                if notes is not None:
                    notes.append(f"{label} missing. Check the large iPhone display slot in App Store Connect.")
                continue
            if not folder.is_dir():
                failures.append(f"{label} missing folder")
                continue
            files = sorted(p for p in folder.iterdir() if not p.name.startswith("."))
            if len(files) not in ((8,) if full_plan else range(1, 11)):
                failures.append(f"{label} check screenshot count")
                continue
            seen = set()
            for position, path in enumerate(files, 1):
                slot = f"{label}/{position:02d}"
                if (path.is_symlink() or not path.is_file()
                        or not re.fullmatch(fr"{position:02d}\.(png|jpe?g)", path.name, re.I)):
                    failures.append(f"{slot} expected numbered PNG or JPEG files in order")
                    continue
                count += 1
                issue = check_image(path, size, seen)
                if issue:
                    failures.append(f"{slot} {issue}")
    return count, failures


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--full-plan", action="store_true", help="Require all four sets of eight")
    args = parser.parse_args()
    notes = []
    try:
        count, issues = check_folder(args.root, args.full_plan, notes=notes)
    except (ImportError, AttributeError):
        parser.error("Use a current Pillow release with Image.has_transparency_data")
    except OSError:
        parser.error("Cannot read the screenshot folders")
    for note in notes:
        print("NOTE", note)
    for issue in issues:
        print("FAIL", issue)
    print(f"Checked {count} local image files. {len(issues)} issues. Manual content review remains required.")
    raise SystemExit(1 if issues else 0)
