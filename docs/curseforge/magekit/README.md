# MageKit CurseForge page

- Description: [../MageKit.md](../MageKit.md), live on CurseForge since Dec 2026. Images point at the CurseForge gallery uploads.
- Summary (the one line under the title): One button for every mage chore: buffs, Arcane Brilliance, conjuring, XP bonuses, portal ring and potion macros.

## Gallery

Upload in this order. Title / description:

| File | Title | Description |
| --- | --- | --- |
| 01-overview.jpg | MageKit | One button for every mage chore on WoW Forever. |
| 02-quick-buff.jpg | Quick Buff | Press one key and everyone gets buffed. |
| 03-raid-brilliance.jpg | Parties and raids | Arcane Brilliance when enough people need it, group by group in raids. |
| 04-conjure-all-set.jpg | Conjure and supplies | Conjures gems, water and food when you run low, then shows All set. |
| 05-xp-bonus.jpg | XP bonus | Keeps Well Fed, your sleeping bag and your camp tent up while you level. |
| 06-portal-ring.jpg | Portal ring | Every teleport and portal you know in one wheel. |
| 07-options.jpg | Options | Set each buff for Solo, Group, Dungeon and Raid, and choose the order. |
| 08-macros-city.jpg | Macros | MK Health, MK Mana and MK Portals, plus reagent reminders in cities. |

## Re-rendering

The live images use real game icons (from wow.zamimg.com) and `real-quickbuff.png`, an in-game
screenshot with the player names changed. They were rendered in a browser: set `window.MK_ICONS`
(icon name -> data URL) and `window.MK_REAL`, load `gallery.js`, then draw each `window.MK_SLIDES`
entry into a 1920 x 1080 canvas through an SVG foreignObject. `node gallery.js out` renders a
preview with stand-in icons.
