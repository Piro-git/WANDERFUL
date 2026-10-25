#!/bin/sh
# Filters an OpenStreetMap extract down to the places the route planner can use
# and writes CSV rows for osm_places.places plus the extract's snapshot time.
#
# Usage: scripts/osm-places/extract.sh <input.osm.pbf> <output-dir>
# Requires osmium-tool and python3.
set -eu

INPUT=$1
OUT=$2
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"

# Planner categories (stay kinds may be unnamed) plus named outdoor features
# that the planner may resolve by exact name.
osmium tags-filter -O -o "$OUT/filtered.osm.pbf" "$INPUT" \
  nwr/tourism nwr/natural nwr/historic nwr/water nwr/mountain_pass \
  nwr/waterway=waterfall nwr/amenity=shelter,restaurant,cafe,biergarten \
  nwr/leisure=park,nature_reserve nwr/boundary=protected_area,national_park \
  nwr/place=locality,hamlet,village,isolated_dwelling nwr/man_made=tower,cross

osmium export -O -f geojsonseq -a type,id,version,timestamp \
  -o "$OUT/filtered.geojsonseq" "$OUT/filtered.osm.pbf"

python3 "$HERE/transform.py" < "$OUT/filtered.geojsonseq" > "$OUT/places.csv"
osmium fileinfo -g header.option.timestamp "$INPUT" > "$OUT/snapshot.txt"
wc -l < "$OUT/places.csv" | tr -d ' '
