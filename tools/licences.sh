#!/usr/bin/env bash
# Gathers the licences of everything that ships inside the game. Run it after changing Godot, Rust or a crate, and commit the result.
# game/licences/ can be read inside the game (Credits); licences/ holds the long ones. tools/export.sh puts both beside the program.
# Needs cargo, godot, and Debian's or Ubuntu's gcc-mingw-w64-x86-64 for its notices. usage: tools/licences.sh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p licences
godot --headless --path /nonexistent -s "$PWD/tools/licences.gd" -- "$PWD/game/licences/Godot Engine (MIT).txt" >/dev/null 2>&1 ||
	godot --headless -s "$PWD/tools/licences.gd" -- "$PWD/game/licences/Godot Engine (MIT).txt" >/dev/null
python3 -I - <<'PY'
import html, json, pathlib, re, subprocess
run = lambda *a: subprocess.run(a, check=True, capture_output=True, text=True).stdout
crates = set()
for target in ("x86_64-pc-windows-gnu", "x86_64-unknown-linux-gnu"):
    for line in run("cargo", "tree", "-p", "sd_ext", "-e", "normal,no-proc-macro", "--target", target, "--prefix", "none", "-f", "{p}").splitlines():
        crates.add(tuple(line.split()[:2]))
meta = json.loads(run("cargo", "metadata", "--format-version", "1", "--locked"))
out, bare = [], []
for p in sorted(meta["packages"], key=lambda p: p["name"]):
    if (p["name"], "v" + p["version"]) not in crates or p["source"] is None:
        continue
    here = pathlib.Path(p["manifest_path"]).parent
    files = sorted(f for f in here.iterdir() if f.is_file() and re.match(r"(?i)(licen[cs]e|copying|notice|unlicense)", f.name))
    # Offered under several: MIT is the one taken where it is on offer.
    mit = [f for f in files if "mit" in f.name.lower()]
    head = f"==== {p['name']} {p['version']} ({p['license']})\n{p['repository'] or ''}\n\n"
    if not files:
        bare.append(f"{p['name']} {p['version']} ({p['license']})")
        continue
    out.append(head + "\n\n".join(f.read_text(errors="replace").strip() for f in (mit or files)) + "\n")
text = "\n".join(out)
if bare:
    text += "\nThese carry no licence file of their own. godot-rust's licence is in \"godot-rust (MPL 2.0).txt\":\n  " + "\n  ".join(bare) + "\n"
pathlib.Path("game/licences/Rust libraries.txt").write_text(text)
root = pathlib.Path(run("rustc", "--print", "sysroot").strip())
page = (root / "share/doc/rust/COPYRIGHT-library.html").read_text()
page = re.sub(r"(?s)<(style|head)\b.*?</\1>", "", page)
words = html.unescape(re.sub(r"<[^>]+>", "", page))
words = re.sub(r"\n[ \t]*(\n[ \t]*)+", "\n\n", words).strip()
pathlib.Path("licences/Rust standard library.txt").write_text(run("rustc", "--version") + "\n" + words + "\n")
gcc = pathlib.Path("/usr/share/doc/gcc-mingw-w64-base/copyright").read_text()
ming = pathlib.Path("/usr/share/doc/mingw-w64-common/copyright").read_text()
exc = (root / "share/doc/rust/licenses/GCC-exception-3.1.txt").read_text()
gpl = (root / "share/doc/rust/licenses/GPL-3.0-or-later.txt").read_text()
pathlib.Path("licences/mingw-w64 and GCC runtime (Windows).txt").write_text(
    "sd_ext.dll contains small parts of the mingw-w64 runtime and of GCC's runtime library (libgcc).\n"
    "libgcc is under the GNU GPL version 3 with the GCC Runtime Library Exception, which allows programs built with it to be shared on any terms.\n\n"
    "==== mingw-w64 ====\n\n" + ming + "\n==== GCC packaging notice ====\n\n" + gcc + "\n==== GCC Runtime Library Exception 3.1 ====\n\n" + exc + "\n==== GNU General Public License 3 ====\n\n" + gpl)
print("crates:", len(out), "with their own text;", ", ".join(bare) or "none", "without")
PY
wc -c licences/* game/licences/*
