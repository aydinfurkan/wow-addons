# WoW addons

My World of Warcraft addons for **WoW Forever**. Each folder is one addon: copy it into
`World of Warcraft\_forever_\Interface\AddOns\`.

| Addon | What it does | CurseForge |
| --- | --- | --- |
| [MageKit](MageKit/) | Quick Buff: one button that casts your next missing mage buff on you or your party | [MageKit Forever](https://www.curseforge.com/wow/addons/magekit-forever) |
| [HordeSense](HordeSense/) | Counts Horde players near you and plays a sound when a new one shows up | [HordeSense](https://www.curseforge.com/wow/addons/hordesense) |

## Releasing

Releases are automatic. Bump `## Version:` in an addon's `.toc` and push to `main`:
the [release workflow](.github/workflows/release.yml) zips that addon's folder, uploads it
to its CurseForge project (`## X-Curse-Project-ID:` in the `.toc`) and tags it
`<addon>-v<version>`. Only addons whose `.toc` changed are released. Run the workflow by
hand (Actions > Release to CurseForge > Run workflow) to release any addon whose
version has no tag yet.

Needs one repository secret: `CF_API_KEY` (or `CF_API_TOKEN`), from CurseForge > Account > API tokens.
WoW Forever's CurseForge game version is set by `CF_GAME_VERSION` (default `1.60.1`).

## CurseForge pages

Descriptions and gallery images live in [docs/curseforge](docs/curseforge/), written to one
[template](docs/curseforge/TEMPLATE.md).
