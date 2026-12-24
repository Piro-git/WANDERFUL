#!/bin/bash
# Mux picture and sound and write captions. Run after `node tools/render.mjs video ...` and `python tools/mix_audio.py`.
#   tools/finish.sh      out/soon.mkv + out/mix.wav    -> the English films
#   tools/finish.sh de   out/de.mkv   + out/mix.de.wav -> the German film
set -euo pipefail; cd "$(dirname "$0")/.."
MIX=out/mix.wav; TITLE="Wanderful: your perfect day outside, planned for you"; DE="${1:-}"
if [ "$DE" = de ]; then MIX=out/mix.de.wav; TITLE="Wanderful: Dein perfekter Tag in der Natur. Für dich geplant."; python3 tools/captions.py out/wanderful-launch.de.srt de; else python3 tools/captions.py out/wanderful-launch.en.srt; fi
enc() { # video audio-start output extra-inputs...
  ffmpeg -v error -y -i "$1" -i "$MIX" -map 0:v -map 1:a -vf "scale=in_range=full:out_range=limited:in_color_matrix=bt601:out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p" \
    -c:v libx264 -preset slow -crf 17 -profile:v high -bf 2 -g 120 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -c:a aac -b:a 256k -shortest -movflags +faststart -metadata title="$TITLE" "$2"
  # 1080p copy for posts and messages
  ffmpeg -v error -y -i "$2" -vf "scale=1920:1080:flags=lanczos" -c:v libx264 -preset slow -crf 18 -profile:v high -bf 2 -g 120 -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv -c:a copy -movflags +faststart "${2%-4k.mp4}-1080p.mp4"; }
if [ "$DE" = de ]; then enc out/de.mkv out/wanderful-launch-deutsch-4k.mp4; exit; fi
enc out/soon.mkv out/wanderful-launch-coming-soon-4k.mp4
if [ -f out/launch-tail.mkv ]; then
  ffmpeg -v error -y -i out/soon.mkv -i out/launch-tail.mkv -filter_complex "[0:v]trim=end_frame=4320,setpts=PTS-STARTPTS[a];[1:v]setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1:a=0" -c:v libx264 -preset veryfast -qp 6 -pix_fmt yuvj444p out/now.mkv
  enc out/now.mkv out/wanderful-launch-now-on-iphone-4k.mp4; rm out/now.mkv
fi
