"""Write the audio bank (docs/AUDIO_SPEC.md section 1, design doc 4.33 / 4.58) from the approved ledger.

Inputs (repo root):
  assets/audio/ledger.json              Lane S rows (in-house, owner approved 2026-12-23 "approved all")
  assets/audio/legacy_biome_sounds.json Lane D rows (the World 1 biome Creator Store sounds, kept under their names)
  MUSIC_L below                         Lane L rows (licensed primaries, tools/audio/PHASE2_CONTRACT.md table)
  uploaded ids: $AUDIO_UPLOADED or /home/dev/AnimeRun/audio-work/upload/uploaded.json (key -> {assetId, moderation});
                a key with no id (or a rejected one) gets Id = "" and stays silent (never an error).
Outputs:
  src/shared/AudioBank.luau              the ledger (AudioBank.Assets[key])
  assets/sfx/AudioBank/<Key>.model.json  one Sound per key with an asset (Lane S and D; L rows are music ids only)
Re-run whenever uploads land:  python3 tools/audio/write_bank.py   (--check: exit 1 if the outputs are stale)
Volumes are placeholders (AUDIO_SPEC 2): the ledger's suggested_volume, else the family default below.
"""

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LEDGER = os.path.join(ROOT, "assets/audio/ledger.json")
LEGACY = os.path.join(ROOT, "assets/audio/legacy_biome_sounds.json")
UPLOADED = os.environ.get("AUDIO_UPLOADED", "/home/dev/AnimeRun/audio-work/upload/uploaded.json")
BANK = os.path.join(ROOT, "src/shared/AudioBank.luau")
FOLDER = os.path.join(ROOT, "assets/sfx/AudioBank")

REVIEWED_S = "2026-12-23 owner, heard (listening page, 'approved all')"
REVIEWED_L = "2026-12-23 lead, Creator Store listing checked (APMOfficial, Roblox-licensed); 2026-12-24 heard by the owner, no Swap or Drop marked (AUDIO_SPEC 8)"
REVIEWED_D = "2026-10-31 rules-auditor (World 1 biome ledger)"

SCRIPTS = {
	"rolls_ui": "tools/audio/gen_rolls_ui.py",
	"race_boss_world": "tools/audio/gen_race_boss_world.py",
	"amb_music": "tools/audio/gen_amb_music.py",
}

# Placeholder volumes when the ledger has no suggested_volume (AUDIO_SPEC 2: bank volumes 0.3-1; ambience keeps
# BIOME_ENVIRONMENT_SPEC 6: loops 0.3 (0.2-0.45), one-shots 0.15-0.25).
FAMILY_VOLUME = {"ui": 0.5, "sfx": 0.6, "sting": 0.9, "music": 0.6, "ambience": 0.3}
KEY_VOLUME = {
	"RaceRunWind": 0.3,  # speed layer; RaceRunner scales it further with speed
	"RaceLeadLose": 0.3,
	"BossWheelClick": 0.4,
	"WorldPortalHum": 0.5,  # 3D, rolloff does the rest
	"WorldRaceGateHum": 0.5,
}
STEP_VOLUME = 0.2  # RaceStep_* (local runner, quiet)
ONESHOT_BASE, ONESHOT_MIN, ONESHOT_MAX = 0.2, 0.15, 0.25

# Lane L primaries (contract table); Fallback = the slot's Lane S key.
MUSIC_L = [
	("MusW1Plaza", "95012971325885", "Akiba Vibe"),
	("MusW2Plaza", "1842959451", "Crystal City"),  # owner 2026-12-23: replaced "Infinite Void" (too close to a JJK technique name)
	("MusW1Race", "9042791658", "Driving Electro Rock"),
	("MusW2Race", "72987766089965", "Digital Revolution"),
	("MusW1Final", "134766455010964", "Cobra Steel (Underscore)"),
	("MusW2Final", "101690334917465", "Unleash the Fire (Underscore)"),
	("MusBossRaga", "1837246602", "Demonic Torment"),
	("MusBossMage", "116315815173589", "Phantom Nova (Underscore)"),
	("MusBossKing", "135102649170289", "The Great Dynasties (Underscore)"),
	("MusBossPhase2", "1843498124", "Into The Abyss - No SFX"),
	("MusWeatherNight", "9040337653", "Night Driver (a)"),
	("MusWeatherGoldRush", "1847692770", "Edm Party Time"),
	("MusStingVictory", "1836473422", "Victory Fanfare Sting"),
	("MusStingRebirth", "1839901317", "Heavenly sting"),
	("MusStingAscension", "9039943805", "Heroic Ascension Tag 1"),
]

KEY_RE = re.compile(r"^[A-Z][A-Za-z0-9]*(_[A-Za-z0-9]+)?$")


def volume_for(e):
	key, fam = e["key"], e["family"]
	if e.get("suggested_volume") is not None:
		return float(e["suggested_volume"])
	if key in KEY_VOLUME:
		return KEY_VOLUME[key]
	if key.startswith("RaceStep_"):
		return STEP_VOLUME
	m = re.search(r"Volume x([0-9.]+)", e.get("notes") or "")
	if m:  # ambience one-shot: "suggested in-game Volume x1.12"
		return round(min(ONESHOT_MAX, max(ONESHOT_MIN, ONESHOT_BASE * float(m.group(1)))), 3)
	return FAMILY_VOLUME[fam]


def looped(e):
	return bool(e.get("loop")) or e["family"] in ("music", "ambience")


def load_ids():
	if not os.path.isfile(UPLOADED):
		return {}
	raw = json.load(open(UPLOADED))
	ids = {}
	for key, row in raw.items():
		aid = str(row.get("assetId") or "")
		mod = str(row.get("moderation") or "")
		if aid.isdigit() and mod.lower() not in ("rejected", "failed"):
			ids[key] = "rbxassetid://" + aid
	return ids


def build():
	ledger = json.load(open(LEDGER))
	legacy = json.load(open(LEGACY))
	ids = load_ids()
	rows = {}
	for e in ledger:
		key = e["key"]
		assert KEY_RE.match(key), key
		assert key not in rows, "duplicate ledger key " + key
		row = {
			"Id": ids.get(key, ""),
			"Lane": "S",
			"Family": e["family"],
			"Source": "%s seed %s" % (SCRIPTS[e["lane"]], e["seed"]),
			"Lufs": e.get("lufs"),
			"Peak": e.get("true_peak"),
			"Seconds": e.get("seconds"),
			"Volume": volume_for(e),
			"Looped": looped(e),
			"Reviewed": REVIEWED_S,
		}
		if len(e.get("variants") or []) > 1:
			row["Variants"] = list(e["variants"])
		rows[key] = row
	for key, d in legacy.items():
		assert key not in rows, "legacy key clashes with the ledger: " + key
		amb = key.startswith("Amb")
		rows[key] = {
			"Id": d["Id"],
			"Lane": "D",
			"Family": "ambience" if amb else "sfx",
			"Source": "%s: %s" % (d.get("Creator") or "?", d.get("Name") or "Creator Store " + d["Id"].split("//")[-1]),
			"Volume": 0.3 if amb else 0.2,
			"Looped": amb,
			"Biome": d.get("Biome"),
			"Reviewed": REVIEWED_D,
		}
	for slot, aid, name in MUSIC_L:
		assert slot in rows, "music slot without its Lane S fallback: " + slot
		key = "MusL_" + slot
		rows[key] = {
			"Id": "rbxassetid://" + aid,
			"Lane": "L",
			"Family": "music" if not slot.startswith("MusSting") else "sting",
			"Source": "APMOfficial: " + name,
			"Volume": rows[slot]["Volume"],
			"Looped": not slot.startswith("MusSting"),
			"Fallback": slot,
			"Reviewed": REVIEWED_L,
		}
	# every variant names a row of its own
	for key, row in rows.items():
		for v in row.get("Variants", []):
			assert v in rows, "%s variant %s has no row" % (key, v)
	return rows


def lua_value(v):
	if isinstance(v, bool):
		return "true" if v else "false"
	if isinstance(v, (int, float)):
		return repr(round(float(v), 3)).rstrip("0").rstrip(".") if isinstance(v, float) else str(v)
	if isinstance(v, list):
		return "{ " + ", ".join(lua_value(x) for x in v) + " }"
	return json.dumps(str(v))


FIELD_ORDER = ["Id", "Lane", "Family", "Source", "Lufs", "Peak", "Seconds", "Volume", "Looped", "Variants", "Fallback", "Biome", "Reviewed"]


def render_bank(rows):
	out = [
		"--!nonstrict",
		"-- GENERATED by tools/audio/write_bank.py from assets/audio/ledger.json, assets/audio/legacy_biome_sounds.json and the",
		"-- licensed music table (tools/audio/PHASE2_CONTRACT.md). Do not edit by hand: edit the inputs and re-run it.",
		"-- The one audio bank (design doc 4.33 / 4.58, docs/AUDIO_SPEC.md section 1). Each key with an asset has its Sound at",
		"-- assets/sfx/AudioBank/<Key>.model.json (ServerStorage/AudioBank, copied to ReplicatedStorage at start). Lanes: S in-house",
		"-- (script + seed), D Creator Store (creator), L Roblox-licensed music (never sold; Fallback = its Lane S slot).",
		'-- Id = "" means not uploaded yet: the key is silent, never an error. Volume is a placeholder (AUDIO_SPEC 2).',
		"local AudioBank = {}",
		"",
		"AudioBank.Assets = {",
	]
	for key in sorted(rows):
		row = rows[key]
		out.append("\t%s = {" % key)
		for f in FIELD_ORDER:
			if f in row and row[f] is not None:
				out.append("\t\t%s = %s," % (f, lua_value(row[f])))
		out.append("\t},")
	out += [
		"}",
		"",
		"-- The keys that have a Sound in the AudioBank folder (Lane S and D rows; Lane L rows are music ids, played by Client/Music).",
		"function AudioBank.HasSound(key)",
		"\tlocal row = AudioBank.Assets[key]",
		'\treturn row ~= nil and row.Lane ~= "L"',
		"end",
		"",
		"return AudioBank",
		"",
	]
	return "\n".join(out)


def render_sound(row):
	props = {"SoundId": row["Id"], "Volume": row["Volume"]}
	if row.get("Looped"):
		props["Looped"] = True
	return json.dumps({"className": "Sound", "properties": props}) + "\n"


def outputs(rows):
	files = {BANK: render_bank(rows)}
	for key, row in rows.items():
		if row["Lane"] != "L":
			files[os.path.join(FOLDER, key + ".model.json")] = render_sound(row)
	return files


def main():
	check = "--check" in sys.argv
	rows = build()
	files = outputs(rows)
	stale = []
	for path, text in files.items():
		old = open(path).read() if os.path.isfile(path) else None
		if old != text:
			stale.append(os.path.relpath(path, ROOT))
			if not check:
				os.makedirs(os.path.dirname(path), exist_ok=True)
				with open(path, "w") as f:
					f.write(text)
	extra = []
	if os.path.isdir(FOLDER):
		want = {os.path.basename(p) for p in files if p.startswith(FOLDER)}
		extra = [n for n in os.listdir(FOLDER) if n not in want]
		if not check:
			for n in extra:
				os.remove(os.path.join(FOLDER, n))
	with_id = sum(1 for r in rows.values() if r["Id"])
	print("[write_bank] %d keys (%d with an id, %d silent); %s" % (len(rows), with_id, len(rows) - with_id, "stale: %d files" % (len(stale) + len(extra)) if check else "wrote %d files, removed %d" % (len(stale), len(extra))))
	if check and (stale or extra):
		for p in (stale + extra)[:20]:
			print("  stale " + p)
		sys.exit(1)


if __name__ == "__main__":
	main()
