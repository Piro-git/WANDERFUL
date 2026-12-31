#!/bin/zsh
# Everything for the given versions, one after the other: tools/all.sh f1.de f2.de f1.en f2.en
cd "$(dirname "$0")/.."; PY=${PY:-python3}
for v in "$@"; do F=${v%.*}; L=${v#*.}; TO=$(python3 -c "import json;print(json.load(open('src/timing/$v.json'))['end'])")
  $PY tools/mix_audio.py $F $L | head -1 && nice node tools/render.mjs video out/$v.mp4 --to $TO --workers ${WORKERS:-1} --query "film=$F&lang=$L" && tools/finish.sh $F $L && rm out/$v.mjpeg || { echo "failed: $v"; exit 1; }
done
