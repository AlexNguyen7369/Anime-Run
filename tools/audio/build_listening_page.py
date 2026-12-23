"""Build the owner's listening page from the Phase 1 lane manifests.

Reads /home/dev/AnimeRun/audio-work/<lane>/manifest.json (+ licensed/candidates.json), converts each OGG to MP3 (the
artifact host reviews MP3, not OGG) into <site>/a/<Key>.mp3, and writes <site>/index.html + <site>/sounds.json.
Usage: python -I build_listening_page.py /home/dev/AnimeRun/audio-work /home/dev/AnimeRun/audio-work/site
"""

import json
import os
import subprocess
import sys

WORK, SITE = sys.argv[1], sys.argv[2]
LANES = ["rolls_ui", "race_boss_world", "amb_music"]
AREA_ORDER = ["Rolls", "UI", "Meta", "Racing", "Boss", "World", "Ambience", "Music"]


def area_of(row):
	a = (row.get("area") or "").strip()
	k = row["key"]
	for name, pre in [
		("Rolls", "Roll"),
		("UI", "Ui"),
		("Meta", "Meta"),
		("Racing", "Race"),
		("Boss", "Boss"),
		("Boss", "Mage"),
		("Boss", "Golem"),
		("Boss", "King"),
		("World", "World"),
		("Ambience", "Amb"),
		("Music", "Mus"),
	]:
		if k.startswith(pre):
			return name
	return {"Roll": "Rolls", "Race": "Racing"}.get(a, a) or "Other"


def main():
	os.makedirs(os.path.join(SITE, "a"), exist_ok=True)
	rows = []
	for lane in LANES:
		mp = os.path.join(WORK, lane, "manifest.json")
		if not os.path.exists(mp):
			print("missing manifest", mp)
			continue
		data = json.load(open(mp))
		data = data if isinstance(data, list) else data.get("sounds", [])
		for r in data:
			key = r["key"]
			src = None
			for cand in [r.get("file"), os.path.join(WORK, lane, "out", r.get("family", ""), key + ".ogg")]:
				if cand:
					p = cand if os.path.isabs(cand) else os.path.join(WORK, lane, cand)
					if os.path.exists(p):
						src = p
						break
			if not src:
				for root, _, files in os.walk(os.path.join(WORK, lane, "out")):
					if key + ".ogg" in files:
						src = os.path.join(root, key + ".ogg")
			if not src:
				print("no audio for", key)
				continue
			dst = os.path.join(SITE, "a", key + ".mp3")
			if not os.path.exists(dst) or os.path.getmtime(dst) < os.path.getmtime(src):
				subprocess.run(
					["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", src, "-c:a", "libmp3lame", "-q:a", "3", dst], check=True
				)
			rows.append(
				{
					"key": key,
					"area": area_of(r),
					"family": r.get("family", ""),
					"purpose": r.get("purpose", ""),
					"replaces": r.get("replaces", "new"),
					"variants": r.get("variants") or [],
					"seconds": r.get("seconds"),
					"lufs": r.get("lufs"),
					"peak": r.get("true_peak"),
					"notes": r.get("notes", ""),
					"vol": r.get("suggested_volume"),
					"lane": lane,
				}
			)
	rows.sort(key=lambda r: (AREA_ORDER.index(r["area"]) if r["area"] in AREA_ORDER else 99, r["key"]))
	lic = []
	lp = os.path.join(WORK, "licensed", "candidates.json")
	skip = {9047773952}  # "Return Of The King": title echoes another franchise; dropped by the lead
	if os.path.exists(lp):
		raw = json.load(open(lp))
		slots = raw.get("slots", {}) if isinstance(raw, dict) else {}
		for slot, v in slots.items():
			lic.append(
				{
					"slot": slot.replace("_", " / "),
					"target": v.get("target", ""),
					"candidates": [
						{
							"assetId": c["assetId"],
							"title": f"{c.get('title')} ({c.get('durationSec')} s)",
							"creator": c.get("creator", ""),
							"url": c.get("storeUrl", ""),
							"reason": c.get("whyFits", "")[:160],
						}
						for c in v.get("candidates", [])
						if c.get("assetId") not in skip
					],
				}
			)
	json.dump({"sounds": rows, "licensed": lic}, open(os.path.join(SITE, "sounds.json"), "w"), indent=0)
	print(len(rows), "sounds,", len(lic) if isinstance(lic, list) else len(lic.get("slots", [])), "licensed entries")


main()
