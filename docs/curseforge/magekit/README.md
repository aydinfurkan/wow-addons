# MageKit CurseForge page

- Description: [../MageKit.md](../MageKit.md). Until the gallery uploads are done the images point at GitHub; swap them for the media.forgecdn.net URLs CurseForge gives each upload.
- Summary (the one line under the title): One button for every mage chore: buffs, curse removal, conjuring, XP bonuses, range, barrier bar, portal ring and potion macros.

## Gallery

Numbered in description order. Upload in this order. Title / description:

| File | Title | Description |
| --- | --- | --- |
| 01-overview.jpg | MageKit | One button for every mage chore on WoW Forever. |
| 02-quick-buff.jpg | Quick Buff | Press one key over and over and everyone gets buffed. |
| 03-range.jpg | Range | Target an enemy and MageKit shows how far it is, in yards, colored your way. |
| 04-barrier.jpg | Barrier | Cast Ice Barrier, Mana Shield, Fire Ward or Frost Ward and a curved bar shows up right of your character. |
| 05-portal-ring.jpg | Portal ring | Click the MK Portals macro and a ring with every teleport and portal you know opens. |
| 06-options.jpg | Options | Every feature has its own tab under MageKit, and each tab starts with Enable for that feature. |

Furkan picked these six (Dec 2026); the other sections have no image. The drawn slides for them stay in gallery.js under `unused`.

The Range, Barrier, Quick Buff and Options mockups follow Furkan's in-game screenshots (Dec 2026).

## Re-rendering

`python3 cutout.py` cuts the addon parts out of the screenshots in shots/ (into shots/cut/), then `node gallery.js /tmp/out` writes the PNGs (1920 x 1080, needs Playwright), then convert to JPG at 1920 x 1080. `node gallery.js /tmp/out 08` renders only the slides whose name starts with 08.
