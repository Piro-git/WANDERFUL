#!/bin/bash
# Picture + sound + subtitles: tools/finish.sh f1|f2 de|en -> out/final/<name>-4k.mp4, -1080p.mp4 and .srt
set -euo pipefail; cd "$(dirname "$0")/.."; F=$1; L=$2; mkdir -p out/final
case $F.$L in f1.de) N="1-elf-tabs-deutsch"; T="Wanderful: Ein einziger Satz. Und raus.";; f1.en) N="1-eleven-tabs-english"; T="Wanderful: One sentence. Then outside.";; f2.de) N="2-diese-stimme-ist-ki-deutsch"; T="Wanderful: Die KI hört zu. Die Karte entscheidet.";; f2.en) N="2-this-voice-is-ai-english"; T="Wanderful: AI listens. The map decides.";; esac
python3 tools/captions.py $F $L "out/final/$N.srt"
X="-c:v libx264 -preset slow -threads 4 -profile:v high -bf 2 -g 120 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv"
[ -n "${AGAIN:-}" ] || nice ffmpeg -v error -y -f mjpeg -framerate 60 -i out/$F.$L.mjpeg -i out/$F.$L.wav -map 0:v -map 1:a -vf "scale=in_range=full:out_range=limited:in_color_matrix=bt601:out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p" \
  $X -crf 16 -c:a aac -b:a 256k -shortest -movflags +faststart -metadata title="$T" "out/final/$N-4k.mp4"
# AGAIN=1 keeps the 4K picture and only makes the 1080p file.
nice ffmpeg -v error -y -i "out/final/$N-4k.mp4" -map 0 -vf "scale=1920:1080:flags=lanczos+accurate_rnd" $X -crf 16 -c:a copy -movflags +faststart "out/final/$N-1080p.mp4"
for q in 4k 1080p; do ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration -of compact=nk=1:p=0 "out/final/$N-$q.mp4"; done
