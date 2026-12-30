# Sources and licences
Everything not listed here was made for this project by the scripts in `art/` and `audio/` or written by hand here.

| What | From | Licence |
|---|---|---|
| Godot Engine 4.7.2, and the works of others inside it | godotengine.org | MIT; the rest as listed in `game/licences/Godot Engine (MIT).txt`, written out by that very engine |
| godot-rust (`godot`, `godot-core`, `godot-ffi`, `godot-cell`) 0.5.6, unchanged | crates.io, source at github.com/godot-rust/gdext | MPL-2.0 |
| serde, serde_core, serde_json, itoa, memchr, zmij, libm, miniz_oxide, adler2, glam, libc | crates.io | MIT, in some cases with others on offer; `game/licences/Rust libraries.txt` |
| Rust standard library | rust-lang.org | MIT / Apache-2.0, and its parts; `licences/Rust standard library.txt` |
| mingw-w64 runtime and libgcc, small parts inside `sd_ext.dll` | mingw-w64.org, gcc.gnu.org | mingw-w64's own terms; GPL-3.0 with the GCC Runtime Library Exception; `licences/mingw-w64 and GCC runtime (Windows).txt` |
| Barlow typeface | github.com/google/fonts, ofl/barlow | SIL OFL 1.1 |

`tools/licences.sh` writes these files again from what is really built. `tools/export.sh` puts all of them in the `licences` folder of the download.
The icon and the starting picture are drawn by `art/icon.py`, with Barlow for the words.
What is made here has no open licence: see the README.

Tools used to make assets but not shipped: Blender 5.3 (bpy), numpy, scipy, Pillow, ffmpeg.
