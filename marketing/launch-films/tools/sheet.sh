#!/bin/zsh
# contact sheet: tools/sheet.sh <stills dir> <out.jpg> [columns] [width]
cd "$(dirname "$0")/.."; n=$(ls $1/*.jpg | wc -l | tr -d ' '); c=${3:-3}; w=${4:-660}
ffmpeg -v error -y -pattern_type glob -i "$1/*.jpg" -vf "scale=$w:-1,tile=${c}x$(( (n + c - 1) / c )):padding=6:color=red" -frames:v 1 -q:v 3 $2
