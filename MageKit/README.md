# MageKit

A mage helper addon for **WoW Forever** (interface 16001).

## Quick Buff

One button (and a keybind) that casts your next missing mage buff on the right person.

- Shows what it will cast and on whom, always as wide as your party frame. A soft, rounded glass panel with no hard outline. A row under it shows the icons of what comes next (with how many people still need a buff), then "+N more". When everything is done it shows only your Gem | Water | Food counts inside a thin grey outline; click Water or Food to conjure more. In combat it glows red. Solo it is smaller and spans from your portrait to the end of your health bar.
- Hover it to see everyone in your party who is missing each buff, and who is out of range.
- Covers **Arcane Intellect** for you and your party, and **Arcane Brilliance** when enough of your party needs it (and you have Arcane Powder).
- In a raid, Arcane Brilliance goes group by group: the subgroup with the most people missing it gets it next (your own party wins a tie). The button shows which group.
- Low-level players get the highest rank they can take (the game refuses a buff more than 10 levels above them), for Arcane Intellect and Amplify / Dampen Magic.
- **Removes curses** first: if you or someone in your party (the whole raid with "Buff the whole raid") has a curse, the button casts **Remove Lesser Curse** on them and shows the curse's name. Out of combat only, like everything on the button. It is a step in the order like the buffs, on everywhere by default.
- Keeps your **armor** up (Mage Armor by default, falls back to Ice or Frost Armor if you haven't learned it yet).
- Optional: **Amplify / Dampen Magic** on the group, and buffing your friendly target outside the group once your group is done.
- A buff with less than 5 minutes left counts as missing (change with `/magekit expire`).
- Sits under your bottom party frame (under your player frame when solo) and moves as people join or leave. Shift+drag moves it anywhere (that unpins it; tick "Pin under party frames" to put it back).
- Right-click the button to open the options. The **Quick Buff** page is one table of every step (Remove Lesser Curse, buffs, mana gem, water, food, XP bonuses), top to bottom in the order Quick Buff does them. Drag a step by its dots (or use its up / down arrows) to move it; the step you hold lights up. "Reset order" puts it back.
- Each row has **Solo**, **Group**, **Dungeon** and **Raid** ticks (nothing ticked = off) and its setting in the same row: Arcane Brilliance at how many missing, how much water and food to keep. Armors and Amplify / Dampen Magic are pick one per column, so you can run Ice Armor solo and Mage Armor in dungeons. Tick only Arcane Brilliance in a column to never cast single Arcane Intellect there.
- Once everyone has their buffs, it **conjures what you're low on**: the mana gems you ticked for where you are (biggest first), then water, then food. When everything is set it shows how much water, food and gems you carry, and the tooltip lists your supplies and reagents.
- Mana gems are ticked per gem like the buffs (all on by default). Water and food are kept everywhere (0 turns one off). Reagents (Arcane Powder, Rune of Teleportation, Rune of Portals) are set on the main MageKit page.
- When you enter a capital city with a reagent below its amount, MageKit reminds you once to buy it (on screen and in chat). Turn it off on the main MageKit page or with `/magekit city off`.
- While you level, it then reminds you of **XP bonuses** (see below).
- In combat, if something was still to do, the box says **In combat** and clicking does nothing until the fight ends (the game doesn't let addons change the button mid-fight, and Forever hides buffs in combat). All set stays as it is.

## XP bonus

Below max level, once your buffs and supplies are done, Quick Buff keeps your XP buffs up. One click uses the item:

- **Well Fed**: eats cooked food when Well Fed is missing (+5% XP from kills for 15 minutes). It picks the highest level food in your bags whose tooltip says it makes you well fed, so conjured food never counts. It waits while you are eating.
- **Cozy Sleeping Bag**: uses it when its XP buff is missing and it is off cooldown.
- **Camp Tent** (off by default): at a campfire (you have Cozy Fire), places your tent when your rested XP is below 5% of a level and Boosted Rest isn't on you.

Hover the button to see which bonuses are up and why one can't be used now. Pick where each one is on (Solo / Group / Dungeon / Raid) on the **Quick Buff** options page, or turn them all on or off with `/magekit xp on|off`.

## Range

Shows how far your enemy target is as a yard band, in one of two styles (Range options page):

- **Range text**: a small glass label under your character, like `20-30 yd`.
- **Half ring**: a soft half ring under your character's feet with the band under it, pulsing when too close.
- **Show text** off: no yards, only the color (a small colored box, or the bare ring). **Show glow** off: no soft glow.

- Your yard ranges, each with its color, in a table on the Range page (default 0-8 blue, 8-30 green, 30-35 red, 35+ grey). Step each edge with the arrows, add, remove and pick each color.
- The game only tells addons whether a spell or interact check reaches, so edges step through the yards it can tell: 8, 28 and your spells' ranges (talents included).
- The half ring pulses when the target is within 8 yd.
- Range options page: style (two picture cards at the top), on/off, only in combat, size, reset position, Move on screen (closes the options, then drag it; right-click when done, also `/magekit range move`), yard ranges.

## Barrier

A curved bar beside your character while Ice Barrier, Mana Shield, Fire Ward or Frost Ward is up (Barrier.lua):

- **Outer line**: time left. **Segments**: damage the barrier can still take, with the number and spell icon under it.
- Fire Ward orange, Frost Ward blue, the others the default color (each color can be changed).
- Classic has no absorb-left API. The bar uses `UnitGetTotalAbsorbs` when the client has it (secret values go straight to the status bars), else the rank's absorb (Ice Barrier + 10% frost spell power) minus `SPELL_ABSORBED` from the combat log, or the `absorbed` part of hits on old clients.
- Barrier options page: which way it curves (two picture cards), show bar, show number, size, Move on screen (also `/magekit barrier move`), reset position, colors. `/magekit barrier` prints what the game tells it.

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

## Commands

`/magekit` opens the options page (also in Esc > Options > AddOns > MageKit, and the addons button by the minimap). `/magekit help` lists the commands. The main ones:

| Command | What it does |
| --- | --- |
| `/magekit anchor party\|free` | Pin under the bottom party frame, or move it yourself |
| `/magekit brilliance 3` | Use Arcane Brilliance when 3+ party members need it (0 = never) |
| `/magekit armor mage\|ice\|frost\|off` | Which armor to keep up |
| `/magekit magic amplify\|dampen\|off` | Amplify / Dampen Magic on the group |
| `/magekit target on\|off` | Also buff your target outside the group |
| `/magekit expire 5` | Minutes left before a buff counts as missing |
| `/magekit keep water 20` | Conjure or buy below this many: `water`, `food`, `powder`, `teleport`, `portal` (0 = off) |
| `/magekit xp on\|off` | XP bonus reminders (cooked food, sleeping bag, camp tent) while leveling |
| `/magekit range on\|off` | Show how far your enemy target is |
| `/magekit barrier on\|off` | Barrier bar for Ice Barrier, Mana Shield and wards |
| `/magekit city on\|off` | Remind you to buy low reagents when you enter a capital |
| `/magekit macros` | Create the MK Portals, MK Health and MK Mana macros |
| `/magekit portals` | Open the portal ring (what MK Portals does) |
| `/magekit reset` | Reset settings and position |

Keybind: Esc > Options > Keybindings > AddOns > MageKit > Quick Buff.

## Tests

`tests/` checks what Quick Buff casts and on whom, against a stubbed game API in Lua 5.1: `pip install lupa`, then `python3 tests/run.py`. They run on every push and pull request. The folder is left out of the packaged addon.

## Install

Copy this `MageKit` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
