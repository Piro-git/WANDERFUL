#!/usr/bin/env python3
"""Uploads extract.sh output into osm_places through the public.osm_places_load RPC.

Usage: upload.py <extract-dir> <region-label>
Environment: OSM_PLACES_SUPABASE_URL, OSM_PLACES_SUPABASE_KEY (publishable key)
and OSM_PLACES_LOAD_TOKEN. Values are read from the environment only and never
printed. Searches keep using the previous load until the new one is published.

A load holds the old and the new rows side by side until cleanup, so it is
capped at MAXIMUM_ROWS (about 110 MB per copy) to stay inside the Supabase Free
500 MB database.
"""
import csv
import json
import os
import sys
import time
import urllib.error
import urllib.request

BATCH = 1000
MAXIMUM_ROWS = 250_000


def rpc(base, key, token, **params):
    body = json.dumps({"token": token, **params}).encode()
    request = urllib.request.Request(
        base.rstrip("/") + "/rest/v1/rpc/osm_places_load", data=body, method="POST",
        headers={"apikey": key, "Content-Type": "application/json", "Accept": "application/json"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            # Client errors are final; the message is the RPC's exception code only.
            if error.code < 500 or attempt == 3:
                sys.exit(f"Load failed: HTTP {error.code} {error.read(300).decode(errors='replace')}")
        except urllib.error.URLError:
            if attempt == 3:
                raise
        time.sleep(2 ** attempt)


def main():
    directory, region = sys.argv[1], sys.argv[2]
    base, key, token = (os.environ[name] for name in
                        ("OSM_PLACES_SUPABASE_URL", "OSM_PLACES_SUPABASE_KEY", "OSM_PLACES_LOAD_TOKEN"))
    if not token:
        sys.exit("Load failed: OSM_PLACES_LOAD_TOKEN is empty (set the repository secret)")
    with open(os.path.join(directory, "snapshot.txt")) as handle:
        snapshot = handle.read().strip()
    with open(os.path.join(directory, "places.csv"), newline="") as handle:
        total = sum(1 for _ in csv.reader(handle))
    if not 1 <= total <= MAXIMUM_ROWS:
        sys.exit(f"Load refused: {total} rows, expected 1 to {MAXIMUM_ROWS}")

    load = rpc(base, key, token, action="begin")["load"]
    sent, batch = 0, []
    with open(os.path.join(directory, "places.csv"), newline="") as handle:
        for row in csv.reader(handle):
            batch.append(row)
            if len(batch) == BATCH:
                sent += rpc(base, key, token, action="rows", load=load, rows=batch)["inserted"]
                batch = []
                print(f"\r{sent} rows", end="", flush=True)
    if batch:
        sent += rpc(base, key, token, action="rows", load=load, rows=batch)["inserted"]
    published = rpc(base, key, token, action="publish", load=load, osm_base=snapshot, region=region)["published"]
    print(f"\rPublished {published} rows ({region}, OSM {snapshot}).")
    while rpc(base, key, token, action="cleanup")["deleted"]:
        pass


if __name__ == "__main__":
    main()
