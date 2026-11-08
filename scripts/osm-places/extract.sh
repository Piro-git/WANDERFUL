#!/bin/sh
# Filters one or more OpenStreetMap extracts down to the places the route
# planner can use and writes CSV rows for osm_places.places plus the snapshot
# time. With several extracts the snapshot is the oldest of them, so the
# planner's age check never trusts data newer than it is.
#
# Usage: scripts/osm-places/extract.sh <output-dir> <input.osm.pbf>...
# Requires osmium-tool and python3.
set -eu

OUT=$1
shift
[ "$#" -ge 1 ] || { echo "No input extracts" >&2; exit 64; }
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"
: > "$OUT/timestamps.txt"

# Planner categories (stay kinds may be unnamed) plus named outdoor features
# that the planner may resolve by exact name.
n=0
for INPUT in "$@"; do
  n=$((n + 1))
  stamp=$(osmium fileinfo -g header.option.timestamp "$INPUT")
  [ -n "$stamp" ] || { echo "Extract without snapshot time: $INPUT" >&2; exit 65; }
  echo "$stamp" >> "$OUT/timestamps.txt"
  osmium tags-filter -O -o "$OUT/filtered-$n.osm.pbf" "$INPUT" \
    nwr/tourism nwr/natural nwr/historic nwr/water nwr/mountain_pass \
    nwr/waterway=waterfall nwr/amenity=shelter,restaurant,cafe,biergarten \
    nwr/leisure=park,nature_reserve,bathing_place,swimming_area nwr/boundary=protected_area,national_park \
    nwr/place=locality,hamlet,village,isolated_dwelling nwr/man_made=tower,cross
done

# Objects on a shared border appear in both extracts; merge keeps one copy.
osmium merge -O -o "$OUT/filtered.osm.pbf" "$OUT"/filtered-*.osm.pbf

osmium export -O -f geojsonseq -a type,id,version,timestamp \
  -o "$OUT/filtered.geojsonseq" "$OUT/filtered.osm.pbf"

python3 "$HERE/transform.py" < "$OUT/filtered.geojsonseq" > "$OUT/places.csv"
sort "$OUT/timestamps.txt" | head -n 1 > "$OUT/snapshot.txt"
wc -l < "$OUT/places.csv" | tr -d ' '
