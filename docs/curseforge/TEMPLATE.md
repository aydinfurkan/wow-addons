# CurseForge description template

One structure and one voice for every addon page (MageKit, HordeSense, the next one).
Write the description in Markdown (CurseForge > Project > Description > Markup type: Markdown).

## Structure

Keep the sections in this order and leave out any that don't apply.

1. **Hook**: one bold sentence. What it does, for whom, and the game ("for mages on WoW Forever").
2. **Hero image**: gallery image 01 (the overview).
3. **At a glance**: 4 to 6 bullets, one per feature. `**Feature name**: what you get, in one line.`
4. **Feature sections**: one `##` heading per feature, most used first. Each section is
   - one sentence on what you do and what happens,
   - 3 to 5 bullets with the details people ask about,
   - the gallery image for it.
5. **Getting started**: 3 or 4 numbered steps, from install to first use.
6. **Commands**: a two-column table, main commands only (`/addon help` lists the rest).
7. **Good to know**: limits and game quirks (combat lockdown, what Forever hides). 2 to 4 bullets.
8. **Feedback**: where to report bugs and ideas, and the source link.

## Voice

- Talk to the player: "you", present tense, short sentences.
- Say what the player gets, not how the code works ("casts your next missing buff", not "scans auras").
- One idea per bullet, at most two lines. No bullet inside a bullet.
- Use the game's exact names (Arcane Brilliance, Rune of Portals, Well Fed) and bold them only where a feature is introduced.
- Use the addon's own UI words exactly as they appear in game (All set, In combat, MK Portals).
- No hype words (ultimate, amazing, best), no em dashes, no emoji.
- Numbers as digits (5 minutes, 3 people).
- No version numbers or changelog in the description: CurseForge shows files and changelogs.

## Gallery images

- 1920 x 1080, JPG. Left: an in-game style mockup. Right: kicker, headline, 3 or 4 bullets in the voice above.
- One image per feature section, numbered in the order of the description (01 is the overview).
- Gallery title = the section heading. Gallery description = the section's first sentence.
- Images live in `docs/curseforge/<addon>/` with the script that renders them, so they can be re-rendered when the UI changes.
- In the description, embed them from GitHub:
  `![Title](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/<addon>/NN-name.jpg)`

## Skeleton

```markdown
**<Hook sentence.>**

![Overview](.../01-overview.jpg)

## At a glance

- **<Feature>**: <one line>.
- ...

## <Feature>

<What you do and what happens, one sentence.>

- <Detail>
- <Detail>

![<Feature>](.../NN-name.jpg)

## Getting started

1. Install with the CurseForge app, or copy the `<Addon>` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
2. ...

## Commands

| Command | What it does |
| --- | --- |
| `/<addon>` | Open the options |

## Good to know

- ...

## Feedback

Found a bug or have an idea? Leave a comment here or open an issue on [GitHub](https://github.com/aydinfurkan/wow-addons).
```
