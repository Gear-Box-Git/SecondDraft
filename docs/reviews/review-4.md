# Review 4: saves, messages, the package and the release (PR 2)

Covers everything between `origin/main` and `wip/review`, read by somebody who wrote none of it.
**Not covered:** the Windows program was exported but not started (Wine does not work here), and the results of the checks on GitHub were not looked at. No new pictures were judged.

## Fixed
For F1 to F5, a new test was run against the old code, where it failed, and the new code, where it passes.

| | Weight | Fault | Now | Test |
|---|---|---|---|---|
| F1 | High | A mission's result that could not be written was forgotten once a conquest was opened, so the game stopped trying to write it | It stays owed until it is written. Only opening another campaign save lets it go | `saves` |
| F2 | High | A campaign save whose war would not open left its older campaign in hand, if none was open yet. Playing on would have written it over the real one | The war is opened first. If it fails, the campaign is not touched | `saves` |
| F3 | Medium | `text_scale=nan` in `settings.cfg` passed the clamp. The same went for every other number | Anything that is not a real number is left at its default | `saves` |
| F4 | Low | Loading settings logged an engine error for each control left as it came | Silent | `saves` |
| F5 | Medium | `--smoke` wrote over the player's `speed.txt` | It writes in the test's own folder | `picture` |
| F6 | Low | An unreadable library was announced as "This save is damaged" | "Your designs and medals could not be opened", then why. Seen to fail before, like the others | `saves` |
| F7 | Low | The manual left out moving over the map and its speed, and said two redrafts in every mission (the last has three). "What is new" told players about a build script | Corrected. Words only, so no test | none |

## Checked and sound

| What | Evidence |
|---|---|
| `--bench` uses and keeps the player's settings | Real run with a prepared folder: it drew with those settings, and `settings.cfg` and the save were the same bytes afterwards. It adds `speed.txt`, as the manual says, a log and the shader cache |
| `--smoke` leaves the player's data alone | The exported Linux game ran all 25 groups beside a prepared player folder: 2954 checks, 0 failed; settings, profile and speed figures the same bytes. Only a log was added |
| Only tested files are published | `publish` waits for `version` and all of `ci.yml`, and takes the very zip that the Windows job ran |
| Permissions | Read everywhere, write only in `publish` |
| Script injection | No `${{ }}` inside any script. The tag is a quoted variable and must equal `v` and the version. A hostile tag and a wrong version were both refused in a local run of that step |
| Checks not weakened | One `continue-on-error`, on the new window step. The old steps are all there |
| Pinned actions | All four hashes match their named tags |
| Versions | `Cargo.toml`, `Cargo.lock`, both Godot files and the changelog say 0.9.0-beta.1 |
| Licences | The Windows zip has Godot and its parts, Rust libraries, godot-rust, Barlow, the Rust standard library, and mingw-w64 with GCC. No other DLL is in it |
| Manual | The control table agrees with `Settings.ACTIONS`; menu names, button names and the save folder agree with the code |

## Open, for the owner to weigh
- **N1, medium.** Finishing a mission from an old slot save writes that older campaign over a later one, without asking. The older copies on disk are not offered in the game. A question before loading would do.
- **N2, medium.** The release accepts a tag on any commit, also one that was never merged. The checks still run on it. Tag protection on GitHub, or a test that the commit is on `main`, would close this.
- **N3, low.** If all four copies of the campaign are unreadable, the campaign screen offers a new one, and starting it removes the mission's save, which holds a sound copy of the campaign. "Continue" on the main menu still opens it until then.
- **N4, low.** A `settings.cfg` that cannot be read is replaced without a word, so changed controls are lost.
- **N5, low.** The Rust version is not pinned. The licence text is from 1.100.1; the machine that builds the release may use another.
- **N6, low.** With `--bench --stay`, "Use Medium and measure again" is not kept. Only developers see it.

**Since then:** N1, N3, N4, N5 and N6 are fixed, with tests in the groups `saves` (N1, N3, N4, N6); N5 is `rust-toolchain.toml`. N2 was closed in `release.yml`.

## Verdict
**Merge:** yes, once the checks are green on the commit that holds these fixes.
**Tag v0.9.0-beta.1:** yes, after the merge, on `main`. Nothing found here should stop a beta. Look at the `windows-pictures` artifact first: that step may fail without stopping a release, and nobody has yet reported seeing the game on a real Windows screen.
