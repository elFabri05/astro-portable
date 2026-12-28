#!/usr/bin/env python3
"""Regenerate assets/geo/cities.tsv from GeoNames (CC BY 4.0).

Download and unzip cities15000.zip, and download countryInfo.txt, from
https://download.geonames.org/export/dump/ then run:

    python3 scripts/build_cities.py cities15000.txt countryInfo.txt

Output columns, ordered by descending population:
name, region (US states only), country, lat, lon, time zone, search aliases.
"""
import pathlib
import sys
import unicodedata


def fold(s):
    """Lower-case and strip accents."""
    s = unicodedata.normalize("NFKD", s.lower())
    return "".join(c for c in s if not unicodedata.combining(c)).strip()


cities, countries = sys.argv[1:3]
names = {}
for line in open(countries, encoding="utf-8"):
    if not line.startswith("#"):
        c = line.rstrip("\n").split("\t")
        names[c[0]] = c[4]

rows = []
for line in open(cities, encoding="utf-8"):
    c = line.rstrip("\n").split("\t")
    aliases = {fold(a) for a in [c[1], c[2], *c[3].split(",")]}
    aliases = sorted(a for a in aliases if len(a) > 2 and a.isascii())
    rows.append((int(c[14] or 0), "\t".join([
        c[1], c[10] if c[8] == "US" else "", names.get(c[8], c[8]),
        f"{float(c[4]):.3f}", f"{float(c[5]):.3f}", c[17], "|".join(aliases),
    ])))
rows.sort(key=lambda r: -r[0])

out = pathlib.Path(__file__).resolve().parent.parent / "assets/geo/cities.tsv"
out.write_text("\n".join(r for _, r in rows) + "\n", encoding="utf-8")
print(len(rows), "cities,", out.stat().st_size, "bytes")
