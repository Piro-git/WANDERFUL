#!/bin/zsh
# Draws the icon and writes the three opaque files of the app. Needs macOS.
set -e
cd "${0:A:h}"
python3 build.py
O=../../../TrailMind/Assets.xcassets/AppIcon.appiconset/TrailMindAppIcon
swift render.swift app-icon.svg $O.png app-icon-dark.svg ${O}Dark.png app-icon-tinted.svg ${O}Tinted.png
sips -g hasAlpha -g pixelWidth -g space $O*.png
