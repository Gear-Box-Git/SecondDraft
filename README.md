# Second Draft
A single-player space strategy game about designing warships that fly themselves. In beta.

- **[How to play](docs/PLAYING.md)** · [What is new](CHANGELOG.md)

- [Rules](docs/DESIGN.md) · [How it is built](docs/ARCHITECTURE.md) · [What it must meet](docs/CHECKLIST.md) · [Decisions](docs/DECISIONS.md) · [Status](docs/STATUS.md) · [Sources](docs/SOURCES.md)

## Making a release
1. Set the version in `Cargo.toml` (the only place it is written), run `cargo check` and `tools/version.sh write`.
2. Write its part in `CHANGELOG.md`, headed `## <version>` with exactly that number: `tools/version.sh notes` prints it, and the release uses it as its notes. Commit, and let the checks pass.
3. On GitHub, open Releases, press "Draft a new release", type the tag `v<version>` on `main` and publish it; or push that tag. The files and notes are added by themselves when the checks have passed. `.github/workflows/release.yml` runs every check again, tests the zip on Windows, and only then publishes it with a checksum. A release made by hand is public at once, but has no files until then. A version with a hyphen, such as `0.9.0-beta.1`, is published as a pre-release.

Publishing is automatic and public from the moment the tag is pushed and the checks pass.

## Licence
No open licence is granted for Second Draft: not for its code, and not for its models, pictures, sounds, words or design. The owner has not chosen one, so until that changes all rights are reserved. Being able to read this repository is not permission to copy or share what is in it.
The works of others inside the game keep their own licences: see [Sources](docs/SOURCES.md).
