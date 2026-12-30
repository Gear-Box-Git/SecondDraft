"""Writes shot lists for preview.sh. python3 sheets.py name [args] > shots.json"""
import json, math, random, re, sys
CAT = json.load(open(__file__.rsplit("/", 1)[0] + "/../data/catalog.json"))
OUT = __import__("os").environ.get("ART_OUT", "/tmp/art/")
RISE = float(re.search(r"^RISE = ([.\d]+)", open(__file__.rsplit("/", 1)[0] + "/hulls.py").read(), re.M)[1])  # how low decks are drawn
LOW = [1, 0, 0, 0, RISE, 0, 0, 0, 1]


def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def norm(a):
    n = math.sqrt(sum(x*x for x in a)); return [x/n for x in a]


def grid(items, cols, cw, ch, view, **k):
    """Lay items out on the plane facing the camera (orthographic)."""
    f = norm([-x for x in view]); r = norm(cross(f, [0, 1, 0])); u = cross(r, f)
    rows = math.ceil(len(items) / cols); out = []
    for i, it in enumerate(items):
        x = (i % cols - (cols - 1) / 2) * cw; y = -((i // cols) - (rows - 1) / 2) * ch
        o = it.get("off", [0, 0, 0])
        out.append({**it, "p": [r[a]*x + u[a]*y + o[a] for a in range(3)]})
    d = 300
    return {"cam": [x*d for x in norm(view)], "at": [0, 0, 0], "ortho": max(rows * ch, cols * cw * 9 / 16), "items": out, "shadow_dist": 600, **k}


def hulls(ember=False, view=(1.0, .55, 1.6), low=False, out="hulls"):
    ids = [h["id"] for h in CAT["hulls"]]
    return grid([{"m": "hulls/" + i + ("_low" if low else ""), "ember": ember} for i in ids], 4, 30, 20.2, view, out=OUT + out + ".png")


FIT = {"top": {"S": "gun_s", "M": "gun_m", "L": "gun_l"}, "bottom": {"S": "pd_s", "M": "gun_m", "L": "beam_l"},
       "side": {"S": ["emitter_s", "missile_s"], "M": ["booster_m", "missile_m", "emitter_m"], "L": ["missile_l", "emitter_l", "missile_l"]}}


def fitted(hid, pos=(0, 0, 0), yaw=0, ember=False, fit=None, **k):
    """A hull with parts on its mounts, as the game will show it."""
    h = next(x for x in CAT["hulls"] if x["id"] == hid); c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    R = lambda v: [c*v[0] + s*v[2], v[1], -s*v[0] + c*v[2]]
    P = lambda v: [a + b for a, b in zip(R(v), pos)]
    out = [{"m": "hulls/" + hid, "b": sum((R(a) for a in ([1, 0, 0], [0, 1, 0], [0, 0, 1])), []), "p": list(pos), "ember": ember, **k}]
    n = {}
    for m in h["mounts"]:
        f = m["face"]; flip = f in ("bottom", "port")
        cols = [[1, 0, 0], [0, -1, 0], [0, 0, -1]] if flip else [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
        if f in ("top", "bottom"): pid = (fit or FIT)[f][m["size"]]
        else:
            l = (fit or FIT)["side"][m["size"]]; i = n.get(f, 0); n[f] = i + 1; pid = l[i % len(l)]
        out.append({"m": "parts/" + pid, "b": sum((R(a) for a in cols), []), "p": P([m["pos"][0], m["pos"][1] * RISE, m["pos"][2]]), "ember": ember, "inst": k.get("inst", {})})
    return out


def parts():
    o = [p["id"] for p in CAT["outside"]]
    top = [i for i in o if i.split("_")[0] in ("gun", "rail", "beam", "pd", "sensor", "armour")]
    side = [i for i in o if i not in top]
    a = grid([{"m": "parts/" + i} for i in top], 5, 5.6, 4.2, (1.0, .75, 1.3), out=OUT + "parts1.png")
    b = grid([{"m": "parts/" + i} for i in side], 5, 5.0, 3.75, (.55, .4, 1.3), out=OUT + "parts2.png")
    c = grid([{"m": "craft/" + i, "s": k, "ember": e} for e in (False, True) for i, k in (("fighter", 1.6), ("missile", 3), ("torpedo", 1.7), ("bomb", 2.4), ("mine", 2), ("scout_drone", 2))], 4, 2.9, 2.2, (1.0, .7, 1.2), out=OUT + "craft.png")
    return [a, b, c]


def rooms(wreck=0.0, out="rooms"):
    o = [p for p in CAT["inside"]]
    inst = {"wreck": wreck, "heat": 1.0 if wreck else 0.0}
    r = []
    for n in range(0, len(o), 28):
        r.append(grid([{"m": "rooms/" + p["id"], "inst": inst} for p in o[n:n + 28]], 7 if n == 0 else 5, 4.0, 4.0 if n == 0 else 3.6, (1.0, 1.05, 1.0), ambient=.5, out=OUT + "%s%d.png" % (out, n // 28 + 1)))
    return r


if __name__ == "__main__":
    n = sys.argv[1]
    if n == "rocks":
        r = [grid([{"m": f"rocks/asteroid_{i}"} for i in range(1, 9)] + [{"m": f"rocks/ice_{i}"} for i in range(1, 5)], 4, 3.4, 2.6, (.6, .5, 1), out=OUT + "rocks.png"),
             grid([{"m": f"debris/plate_{i}", "s": 7} for i in range(1, 9)] + [{"m": f"debris/hulk_{i}", "inst": {"scorch": .5, "power": 0, "wear": .8}} for i in range(1, 5)], 4, 20, 14, (.7, .5, 1), out=OUT + "debris.png")]
    if n == "bases":
        r = [{"out": OUT + f"base{j}.png", "cam": c, "at": [0, 0, 0], "fov": 32, "shadow_dist": 300, "items": [{"m": "bases/" + b, "ember": e}] + ([{"m": "hulls/destroyer_lark", "p": d}] if d else [])}
             for j, (b, e, c, d) in enumerate((("slip", False, [22, 20, 82], [13.5, 6.6, 1.5]), ("foundry", True, [-46, 26, 92], None), ("depot", False, [24, 24, 60], None), ("yard", False, [-46, 34, 98], [18.8, 6.6, 1.5])))]
    if n == "parts": r = parts()
    if n == "rooms": r = rooms() + (rooms(1.0, "wreck") if len(sys.argv) > 2 else [])
    if n == "hulls": r = [hulls(), hulls(True, (-1.0, .4, 1.5), out="hulls_e")]
    if n == "fit":
        i = sys.argv[2]; d = float(sys.argv[3])
        r = [{"out": OUT + "f1.png", "cam": [d*.18, d*.22, d*.96], "at": [.8, 0, 0], "fov": 30, "sky": "front", "items": fitted(i)},
             {"out": OUT + "f2.png", "cam": [-d*.62, d*.16, d*.75], "at": [0, 0, 0], "fov": 30, "sky": "dust", "items": fitted(i, ember=True)}]
    if n == "fits":  # every hull with parts on, four to a sheet
        r = []; ids = [h["id"] for h in CAT["hulls"]]
        for k in range(0, 12, 4):
            it = []
            for j, i in enumerate(ids[k:k + 4]):
                ff = fitted(i, ember=bool(len(sys.argv) > 2)); sc = {"corvette": 1.55, "bomber": 1.35, "destroyer": 1.0, "cruiser": .9, "carrier": .82, "hauler": 1.25}[i.split("_")[0]]
                it.append((ff, ((j % 2) * 2 - 1) * 13.5, (1 - 2 * (j // 2)) * 6.6, sc))
            items = []
            for ff, x, y, sc in it:
                for q in ff: items.append({**q, "p": [q["p"][0] * sc + x, q["p"][1] * sc + y, q["p"][2] * sc], "b": [v * sc for v in q["b"]]})
            r.append({"out": OUT + f"fits{k // 4 + 1}.png", "cam": [16, 14, 74], "at": [0, 0, 0], "fov": 22, "shadow_dist": 200, "items": items})
    if n == "breach":
        # the real rooms of a made-up Lark behind real holes
        X0, Z0 = 13 / 2, 6 / 2
        def rm(pid, deck, x, z, w, d, **k): return {"m": "rooms/" + pid, "b": LOW, "p": [x + w / 2 - X0, (deck * 2 - 3) * RISE, z + d / 2 - Z0], "inst": k}
        lk = next(h for h in CAT["hulls"] if h["id"] == "destroyer_lark"); it = []
        for d, k in enumerate(lk["decks"]):
            for i, w in enumerate(k["widths"]):
                for q in range(w):
                    x = i + k["offset"]; z = (6 - w) // 2 + q
                    it.append({"m": "deck/" + ("floor_a" if (x + z) % 3 else "floor_b"), "b": LOW, "p": [x + .5 - X0, (d * 2 - 3) * RISE, z + .5 - Z0]})
            it.append({"m": "deck/lift_shaft", "b": LOW, "p": [8.5 - X0, (d * 2 - 3) * RISE, 2.5 - Z0]})
        B = {"wreck": 1.0, "heat": 1.0}
        it += [rm("engine_l", 1, 0, 2, 3, 3), rm("generator_l", 1, 3, 3, 3, 3), rm("computer_l", 1, 6, 3, 3, 3, **B), rm("shield_core_m", 1, 9, 3, 2, 2), rm("fuel_m", 1, 4, 0, 2, 2),
               rm("ammo_m", 2, 6, 3, 2, 2), rm("battery_m", 2, 4, 4, 2, 2), rm("fuel_long", 2, 1, 4, 3, 2), rm("battery_l", 0, 2, 3, 3, 3), rm("fuel_m", 0, 5, 4, 2, 2, **B), rm("repair_m", 0, 7, 3, 2, 2)]
        f = fitted("destroyer_lark")
        ho = [[.9, .3, 3.4, 1.55, .9], [-.6, 2.4, 3.2, .9, .4], [2.0, -2.2, 3.4, .6, .05]]
        f1 = json.loads(json.dumps(f)); f1[0]["mat"] = {"holes": ho}; f1 = [x for x in f1 if not (x["m"] == "parts/emitter_m" and x["p"][2] > 0)]
        f2 = json.loads(json.dumps(f)); f2 = [f2[0]]; f2[0]["mat"] = {"cut_normal": [0, 0, 1], "cut_offset": 1.2}
        li = [{"d": [-0.45, -0.75, -0.55], "c": [0.92, 0.96, 1.0], "e": 2.4, "sh": True}, {"d": [-0.9, 0.25, 0.25], "c": [1.0, 0.42, 0.12], "e": 1.3}, {"p": [1, 1, 2], "c": [1, .5, .2], "e": 1.2, "r": 5}]
        r = [{"out": OUT + "b1.png", "cam": [6, 5, 22], "at": [.8, .2, 0], "fov": 30, "sky": "front", "items": f1 + it, "lights": li},
             {"out": OUT + "b2.png", "cam": [8, 12, 26], "at": [.5, 0, 0], "fov": 32, "sky": "clear", "items": f2 + it, "ambient": .5}]
    if n == "hull":
        i = sys.argv[2]; d = float(sys.argv[3]) if len(sys.argv) > 3 else 40
        r = [{"out": OUT + "h1.png", "cam": [d*.5, d*.25, d*.83], "at": [0, 0, 0], "fov": 30, "items": [{"m": "hulls/" + i}]},
             {"out": OUT + "h2.png", "cam": [-d*.55, d*.18, d*.75], "at": [0, 0, 0], "fov": 30, "items": [{"m": "hulls/" + i, "ember": True}]}]
    if n == "hero":  # two fleets across the front line
        items = []
        for hid, p, yaw, e in (("cruiser_bastion", (-13, -3.2, 6), -14, False), ("destroyer_lark", (-17, 6.2, -12), -8, False), ("corvette_wren", (4, -9.5, 12), 14, False),
                               ("cruiser_halberd", (21, 6.6, -16), 190, True), ("destroyer_shrike", (17, -2.6, -2), 200, True), ("bomber_anvil", (24, -9.5, 2), 172, True)):
            items += fitted(hid, p, yaw, e)
        rnd = random.Random(5)
        for k in range(14):
            items.append({"m": f"rocks/asteroid_{k % 8 + 1}", "p": [rnd.uniform(-30, 34), rnd.uniform(-14, 14), rnd.uniform(-45, -20)], "s": rnd.uniform(.4, 1.5)})
        for k in range(10): items.append({"m": f"debris/plate_{k % 8 + 1}", "p": [rnd.uniform(-4, 10), rnd.uniform(-6, 6), rnd.uniform(-4, 12)], "s": rnd.uniform(.4, .9)})
        for k in range(6): items.append({"m": "craft/fighter", "p": [-2 + k * 1.5, 2.5 + (k % 3) * .7, 8 - k], "ember": k > 3, "s": 1.0})
        li = [{"d": [0.45, -0.75, -0.55], "c": [0.92, 0.96, 1.0], "e": 2.4, "sh": True}, {"d": [-0.9, 0.15, 0.25], "c": [1.0, 0.42, 0.12], "e": 1.5}]
        r = [{"out": OUT + "hero.png", "cam": [2, 5, 62], "at": [2, 0, 0], "fov": 36, "sky": "front", "items": items, "lights": li, "shadow_dist": 160}]
    print(json.dumps(r))
