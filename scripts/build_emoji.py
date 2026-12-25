#!/usr/bin/env python3
"""Write the emoji list the keyboard loads: one line per category, separated by spaces.

usage: build_emoji.py EMOJIBASE_EN_DATA_JSON OUT_FILE
The input is en/data.json of the npm package emojibase-data (MIT).
"""
import json
import sys

# Smileys, people, nature, food, activities, travel, objects, symbols, flags.
GROUPS = [0, 1, 3, 4, 6, 5, 7, 8, 9]
NEWEST = 15  # Emoji 15.0 came with iOS 16.4.

emoji = [e for e in json.load(open(sys.argv[1])) if e.get("group") in GROUPS and e["version"] <= NEWEST]
emoji.sort(key=lambda e: e["order"])
with open(sys.argv[2], "w") as out:
    for group in GROUPS:
        print(" ".join(e["emoji"] for e in emoji if e["group"] == group), file=out)
