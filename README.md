# MageKit

A mage helper addon for **WoW Forever** (interface 16001).

## Quick Buff

One button (and a keybind) that casts your next missing mage buff on the right person.

- Shows the buff it will cast, who gets it, and how many buffs are still missing (the number in the corner).
- Hover it to see everyone in your party who is missing each buff, and who is out of range.
- Covers **Arcane Intellect** for you and your party, and **Arcane Brilliance** when enough of your party needs it (and you have Arcane Powder).
- Keeps your **armor** up (Mage Armor by default, falls back to Ice or Frost Armor if you haven't learned it yet).
- Optional: **Amplify / Dampen Magic** on the group, and buffing your friendly target outside the group once your group is done.
- A buff with less than 5 minutes left counts as missing (change with `/mk expire`).
- Sits under your bottom party frame (under your player frame when solo) and moves as people join or leave. `/mk anchor free` lets you drag it anywhere.
- Works out of combat only (the button turns red in combat).

## Commands

`/mk` or `/magekit` lists everything. The main ones:

| Command | What it does |
| --- | --- |
| `/mk anchor party\|free` | Pin under the bottom party frame, or move it yourself |
| `/mk offset 0 -6` | Nudge the pinned button |
| `/mk lock` / `/mk unlock` | Lock the button, or unlock it to drag it (free mode) |
| `/mk brilliance 3` | Use Arcane Brilliance when 3+ party members need it (0 = never) |
| `/mk armor mage\|ice\|frost\|off` | Which armor to keep up |
| `/mk magic amplify\|dampen\|off` | Amplify / Dampen Magic on the group |
| `/mk target on\|off` | Also buff your target outside the group |
| `/mk expire 5` | Minutes left before a buff counts as missing |
| `/mk reset` | Reset settings and position |

Keybind: Esc > Options > Keybindings > AddOns > MageKit > Quick Buff.

## Install

Copy the `MageKit` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
