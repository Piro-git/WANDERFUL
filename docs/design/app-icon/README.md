# App icon

The new Buddy as a close-up, chosen by the owner on 2026-12-31. It replaces the first mascot (2026-11-13).

- `build.py` takes the portrait from `../mascot/svg/buddy-head.svg` unchanged, scales it 6.46× and lets the
  body run off the bottom edge. Sky, sun and peaks have no outline, so the face reads first at small sizes.
- `render.sh` writes the three opaque 1024 × 1024 files in `TrailMind/Assets.xcassets/AppIcon.appiconset`:
  light, dark (night sky) and tinted (brightness only, the system adds the colour).
