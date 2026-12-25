#!/bin/bash
# Usage: fetch_osm.sh NAME S,W,N,E   Writes raw/NAME/{roads,buildings,land}.json
cd "$(dirname "$0")"; n=$1; b=$2; mkdir -p raw/$n
q() { case $1 in
roads) echo '(way["highway"~"^(motorway|trunk|primary|secondary|tertiary|residential|unclassified|living_street|motorway_link|trunk_link|primary_link|secondary_link|tertiary_link)$"];);';;
buildings) echo '(way["building"];way["building:part"];relation["building"];);';;
land) echo '(way["natural"~"^(coastline|water|beach)$"];relation["natural"~"^(water|beach)$"];way["leisure"~"^(park|swimming_pool|golf_course|marina|pitch)$"];node["natural"="tree"];way["natural"="tree_row"];way["man_made"~"^(pier|breakwater)$"];);';;
esac; }
for k in roads buildings land; do
  for i in 1 2 3 4; do
    curl -s -A "map-build-script" --max-time 80 -o raw/$n/$k.json -w "$n $k %{http_code} %{size_download}\n" --data-urlencode "data=[out:json][timeout:75][bbox:$b];$(q $k)out tags geom;" https://overpass-api.de/api/interpreter
    python3 -I -c "import json,sys;d=json.load(open(sys.argv[1]));sys.exit(not d['elements'] or 'remark' in d)" raw/$n/$k.json 2>/dev/null && continue 2
    sleep $((i*3))
  done; echo "$n $k FAILED"
done
