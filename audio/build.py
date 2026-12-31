"""Turns the two render tables into what the game reads (game/audio/sound_table.gd) and the list people read
(audio/README.md). Run after sfx.py or music.py."""
import glob
import os

from synth import HERE, OUT, json

ROOT = os.path.join(HERE, "..")


def gd(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float, str)):
        return json.dumps(v)
    if isinstance(v, list):
        return "[" + ", ".join(gd(x) for x in v) + "]"
    return "{" + ", ".join(f"{json.dumps(k)}: {gd(x)}" for k, x in v.items()) + "}"


GROUPS = [("Interface", lambda i, d: d["bus"] == "Interface" and not i.startswith("comm_")),
          ("Speakers (the words are on screen; this only says who)", lambda i, d: i.startswith("comm_")),
          ("Weapons", lambda i, d: i.split("_")[0] in ("gun", "rail", "beam", "pd", "flak", "missile", "torpedo", "bomb", "fighter", "base") and "lost" not in i and "walls" not in i),
          ("Impacts", lambda i, d: i.startswith(("hit_", "breach", "miss", "intercept"))),
          ("Failures and repairs", lambda i, d: i.startswith(("shield", "power", "ammo", "fire", "computer", "backup", "drifting", "weapon", "room", "mount_lost", "plate", "breakup", "base_", "fighters", "fighter_lost", "withdraw"))),
          ("Engines", lambda i, d: i.startswith(("engine", "booster"))),
          ("Map", lambda i, d: d["bus"] == "Effects"),
          ("Places", lambda i, d: d["bus"] == "Ambience")]

CUE_USE = {
    "menu": "title screen", "yard": "yard and designer", "map": "the belt; calm, under way, tense", "battle": "battles",
    "foreman": "battles against the Foreman", "rewind": "aftermath, report and rewinding", "victory": "battle or mission won, then `rewind`",
    "defeat": "battle or mission lost, then `rewind`", "ending_mend": "ending: the belt is made whole (settled, major)",
    "ending_forge": "ending: keep building (strong, open)", "credits": "after an ending's own music, then `menu`"}


def main():
    sfx = json.load(open(os.path.join(HERE, "sfx_table.json")))
    mus = json.load(open(os.path.join(HERE, "music_table.json")))
    keep = ("bus", "voices", "prio", "jitter", "reach", "cap", "loop", "files", "rev", "len")
    L = ["extends RefCounted", "## Written by audio/build.py. Do not edit by hand.", "", "const SOUNDS := {"]
    L += [f"\t{json.dumps(i)}: {gd({k: d[k] for k in keep if k in d})}," for i, d in sfx.items()]
    L += ["}", "", "const CUES := {"]
    L += [f"\t{json.dumps(i)}: {gd({k: d[k] for k in ('bpm', 'bars', 'loop', 'length', 'stems', 'colour')})}," for i, d in mus.items()]
    L += ["}", ""]
    open(os.path.join(ROOT, "game", "audio", "sound_table.gd"), "w").write("\n".join(L))

    have = {os.path.basename(f)[:-4] for f in glob.glob(OUT + "/sfx/*.ogg")}
    want = {f for d in sfx.values() for f in d["files"] + ([d["rev"]] if "rev" in d else [])}
    stems = {os.path.basename(f)[:-4] for f in glob.glob(OUT + "/music/*.ogg")}
    wants = {s for d in mus.values() for s in d["stems"]}
    assert have == want, ("effects on disk and in the table differ", have ^ want)
    assert stems == wants, ("music on disk and in the table differ", stems ^ wants)

    M = [open(os.path.join(HERE, "README.head.md")).read().rstrip(), "", "## Music", "",
         "Loudness is LUFS over the whole cue with every layer up (colour layers left out). Peaks are true peaks with everything up.", "",
         "| Cue | Use | Length | Tempo | Loop | Loudness | Peak | Layers (alone, LUFS) |", "|---|---|---|---|---|---|---|---|"]
    for i, d in mus.items():
        M.append(f"| `{i}` | {CUE_USE[i]} | {d['length']:.0f} s | {d['bpm']} | {'yes' if d['loop'] else 'no'} | {d['lufs']} | {d['peak']} | " + ", ".join(f"`{s}` {v}" for s, v in d["stem_lufs"].items()) + " |")
    M += ["", "## Effects", "", "Loudness is the loudest 400 ms in LUFS (loops and places: the whole loop). Ticks shorter than that read low; their peak is the guide.",
          "Takes: how many versions; one is picked at random, never the same twice running. R = also has a backwards take."]
    left = dict(sfx)
    for name, test in GROUPS:
        rows = [(i, d) for i, d in left.items() if test(i, d)]
        for i, _d in rows:
            del left[i]
        M += ["", f"### {name}", "", "| Id | Use | Length | Takes | Loudness | Peak | At once | Caption |", "|---|---|---|---|---|---|---|---|"]
        for i, d in rows:
            M.append(f"| `{i}` | {d['use']} | {d['len']:.1f} s{' loop' if d['loop'] else ''} | {len(d['files'])}{' R' if 'rev' in d else ''} | {max(d['got'])} | {d['peak']} | {d['voices']} | {d['cap'].replace('{at}', ', *where*')} |")
    assert not left, left
    size = sum(os.path.getsize(f) for f in glob.glob(OUT + "/*/*.ogg")) / 1e6
    M += ["", f"{len(sfx)} effect ids in {len(have)} files, {len(mus)} cues in {len(stems)} files, {size:.1f} MB in all.", ""]
    open(os.path.join(HERE, "README.md"), "w").write("\n".join(M))
    print(M[-2])


if __name__ == "__main__":
    main()
