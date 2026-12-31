#!/bin/bash
# Turn the generated clips into smooth single frames that the page can seek through.
set -euo pipefail; cd "$(dirname "$0")/.."
go() { mkdir -p "out/frames/$1"; nice -n 15 ffmpeg -v error -y -t "$3" -i "assets/clips/$1.mp4" -vf "minterpolate=fps=$2:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:vsbmc=1" -q:v 3 "out/frames/$1/%04d.jpg"; echo "$1 $(ls "out/frames/$1" | wc -l)"; }
go night 80 5.2; go ridge 60 5.2; go rain 60 4.4
