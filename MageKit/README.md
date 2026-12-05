# MageKit

A mage helper addon for **WoW Forever** (interface 16001).

## Quick Buff

One button (and a keybind) that casts your next missing mage buff on the right person.

- Shows what it will cast and on whom, with the full spell name (the box grows when a name is long). A small box under it says how many more things are waiting ("+2 more"), and a thin line along the bottom fills up as you work through them. When everything is done it says **All set** in green, with a green border.
- Hover it to see everyone in your party who is missing each buff, and who is out of range.
- Covers **Arcane Intellect** for you and your party, and **Arcane Brilliance** when enough of your party needs it (and you have Arcane Powder).
- In a raid, Arcane Brilliance goes group by group: the subgroup with the most people missing it gets it next (your own party wins a tie). The button shows which group.
- Low-level players get the highest rank they can take (the game refuses a buff more than 10 levels above them), for Arcane Intellect and Amplify / Dampen Magic.
- Keeps your **armor** up (Mage Armor by default, falls back to Ice or Frost Armor if you haven't learned it yet).
- Optional: **Amplify / Dampen Magic** on the group, and buffing your friendly target outside the group once your group is done.
- A buff with less than 5 minutes left counts as missing (change with `/magekit expire`).
- Sits under your bottom party frame (under your player frame when solo) and moves as people join or leave. `/magekit anchor free` lets you drag it anywhere.
- Right-click the button to open the options. The Buffs page is a table: tick each buff **None**, or for **Solo**, **Group**, **Dungeon** and **Raid**. Armors and Amplify / Dampen Magic are pick one per column, so you can run Ice Armor solo and Mage Armor in dungeons. Tick only Arcane Brilliance in a column to never cast single Arcane Intellect there.
- Once everyone has their buffs, it **conjures what you're low on**: the mana gems you ticked for where you are (biggest first), then water, then food. When everything is set it shows how much water, food and gems you carry, and the tooltip lists your supplies and reagents.
- On the **Supplies** page, mana gems are a table like the buffs one (None / Solo / Group / Dungeon / Raid per gem, all on by default). Set how many to keep (0 turns one off) for water, food, and the reagents Arcane Powder, Rune of Teleportation and Rune of Portals.
- When you enter a capital city with a reagent below its amount, MageKit reminds you once to buy it (on screen and in chat). Turn it off on the Supplies page or with `/magekit city off`.
- While you level, it then reminds you of **XP bonuses** (see below).
- In combat it keeps working, casting what it had ready when the fight started (the game doesn't let addons change it mid-fight, so it gets a faint red tint and catches up when combat ends).

## XP bonus

Below max level, once your buffs and supplies are done, Quick Buff keeps your XP buffs up. One click uses the item:

- **Well Fed**: eats cooked food when Well Fed is missing (+5% XP from kills for 15 minutes). It picks the highest level food in your bags whose tooltip says it makes you well fed, so conjured food never counts. It waits while you are eating.
- **Cozy Sleeping Bag**: uses it when its XP buff is missing and it is off cooldown.
- **Camp Tent**: at a campfire (you have Cozy Fire), places your tent when your rested XP is below 5% of a level and Boosted Rest isn't on you.

Hover the button to see which bonuses are up and why one can't be used now. Pick where each one is on (None / Solo / Group / Dungeon / Raid) on the **XP bonus** options page, or turn them all on or off with `/magekit xp on|off`.

## Portal ring

Open `/magekit` and drag the **MK Portals** icon from the Macros section to your action bar (or run `/magekit macros` and drag it from Character Macros).
Clicking it opens a round wheel in the middle of your screen with the teleports and portals you know: teleports inside, portals outside, city names around the edge.
Hover a spell to see its name and your rune count in the middle; spells you have no rune for are greyed out. Your Hearthstone sits in the center: click it to go home (it shows where, and the cooldown).
Click a spell to cast it. Esc, right-click, the center or the macro again closes the ring. It works out of combat only.

## Potion macros

**MK Health** and **MK Mana** sit next to it on the options page. Each shows the icon and count of the best item in your bags, and one click uses it.

- **MK Mana**: your biggest mana gem (Ruby, Citrine, Jade, Agate), then your biggest mana potion.
- **MK Health**: your best Healthstone, then your biggest healing potion.

Gems and Healthstones are on a different cooldown from potions. Out of combat MageKit checks the cooldowns and puts whatever is ready first.
In combat the game doesn't let addons edit macros, so the button alternates: free item, potion, free item, potion.
You used the free item first, so its cooldown ends first. It starts over when combat ends.

## Sit macro

**MK Sit** sits down and eats and drinks in one click: your best water and your best food, so you get mana and health back together. It skips the water when your mana is full and the food when your health is full, and its icon is the water it drinks (the food when your mana is full).
At the same level, conjured water and food go first, before anything you bought. With only one of them in your bags it uses that one, and with neither it just sits.
The icon shows the water it will drink. Like eating, it works out of combat only.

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
| `/magekit keep water 20` | Conjure or buy below this many: `water`, `food`, `powder`, `teleport`, `portal` (0 = off) |
| `/magekit xp on\|off` | XP bonus reminders (cooked food, sleeping bag, camp tent) while leveling |
| `/magekit city on\|off` | Remind you to buy low reagents when you enter a capital |
| `/magekit macros` | Create the MK Portals, MK Health, MK Mana and MK Sit macros |
| `/magekit portals` | Open the portal ring (what MK Portals does) |
| `/magekit reset` | Reset settings and position |

Keybind: Esc > Options > Keybindings > AddOns > MageKit > Quick Buff.

## Tests

`tests/` checks what Quick Buff casts and on whom, against a stubbed game API in Lua 5.1: `pip install lupa`, then `python3 tests/run.py`. They run on every push and pull request. The folder is left out of the packaged addon.

## Install

Copy this `MageKit` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
