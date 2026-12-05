# MageKit

A mage helper addon for **WoW Forever** (interface 16001).

## Quick Buff

One button (and a keybind) that casts your next missing mage buff on the right person.

- Shows the buff it will cast, who gets it, and how many buffs are still missing (the number in the corner).
- Hover it to see everyone in your party who is missing each buff, and who is out of range.
- Covers **Arcane Intellect** for you and your party, and **Arcane Brilliance** when enough of your party needs it (and you have Arcane Powder).
- Keeps your **armor** up (Mage Armor by default, falls back to Ice or Frost Armor if you haven't learned it yet).
- Optional: **Amplify / Dampen Magic** on the group, and buffing your friendly target outside the group once your group is done.
- A buff with less than 5 minutes left counts as missing (change with `/magekit expire`).
- Sits under your bottom party frame (under your player frame when solo) and moves as people join or leave. `/magekit anchor free` lets you drag it anywhere.
- Right-click the button to open the options. Pick your buffs on the Buffs page by clicking their icons.
- Works out of combat only (the button turns red in combat).

## Commands

`/magekit` opens the options page (also in Esc > Options > AddOns > MageKit, and the addons button by the minimap). `/magekit help` lists the commands. The main ones:

| Command | What it does |
| --- | --- |
| `/magekit anchor party\|free` | Pin under the bottom party frame, or move it yourself |
| `/magekit offset 0 -6` | Nudge the pinned button |
| `/magekit lock` / `/magekit unlock` | Lock the button, or unlock it to drag it (free mode) |
| `/magekit brilliance 3` | Use Arcane Brilliance when 3+ party members need it (0 = never) |
| `/magekit armor mage\|ice\|frost\|off` | Which armor to keep up |
| `/magekit magic amplify\|dampen\|off` | Amplify / Dampen Magic on the group |
| `/magekit target on\|off` | Also buff your target outside the group |
| `/magekit expire 5` | Minutes left before a buff counts as missing |
| `/magekit reset` | Reset settings and position |

Keybind: Esc > Options > Keybindings > AddOns > MageKit > Quick Buff.

## Install

Copy this `MageKit` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
