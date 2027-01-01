# MageKit

A mage helper addon for **WoW Forever** (interface 16001).

## Quick Buff

One button (and a keybind) that casts your next missing mage buff on the right person.

- Shows what it will cast and on whom, always as wide as your party frame. A soft, rounded glass panel with no hard outline. A row under it shows the icons of what comes next (with how many people still need a buff), then "+N more". When everything is done it shows only your Gem | Water | Food counts inside a thin grey outline; click Water or Food to conjure more. In combat the panel turns grey, with no glow. Solo it is smaller and spans from your portrait to the end of your health bar.
- Hover it to see everyone in your party who is missing each buff, and who is out of range.
- Covers **Arcane Intellect** for you and your party, and **Arcane Brilliance** when enough of your party needs it (and you have Arcane Powder).
- In WoW Forever one Arcane Brilliance covers the whole raid, so in a raid people missing it count together, whatever their raid group.
- Low-level players get the highest rank they can take (the game refuses a buff more than 10 levels above them), for Arcane Intellect and Amplify / Dampen Magic.
- **Removes curses** first: if you or someone in your party (the whole raid with "Who gets buffs" on Raid) has a curse, the button casts **Remove Lesser Curse** on them and shows the curse's name. Out of combat only, like everything on the button. It is a step in the order like the buffs, on everywhere by default.
- Keeps your **armor** up (by default Ice Armor solo, in groups and in PvP raids, Mage Armor in dungeons and PvE raids; falls back to Ice or Frost Armor if you haven't learned Mage Armor yet). Default buffs: Arcane Intellect everywhere, Arcane Brilliance in raids, Dampen Magic solo and in a group without a healer.
- Optional: **Amplify / Dampen Magic** on the group.
- **Buff my target**: select a friendly player and the Quick Buff box slides out a small part at its right end. Click it to cast **Arcane Intellect** on them (the rank their level can take). Grey with a green check (and the time left): they already have it. When MageKit can't read their buffs, the game's own aura display shows the check. `/magekit target` prints what the game lets MageKit see. Red: out of range. It flashes when the buff lands, and is hidden in combat. Turn it off with "Target button" on the Quick Buff tab or `/magekit target off`.
- In battlegrounds the game hides buffs from addons, so there Quick Buff goes by memory: what it last read, what you cast with the button, and who died since. Someone it knows nothing about gets the buff once. When the game answers "A more powerful spell is already active", it leaves that person alone for 10 minutes (or until they die) and goes on to the next one.
- A buff with less than 5 minutes left counts as missing.
- Sits under your bottom party frame (under your player frame when solo) and moves as people join or leave. Shift+drag moves it anywhere (that unpins it; pick "Stay **under the party frames**" on the options page to put it back).
- Right-click the button (or the target button) to open its **Quick Buff** options tab. The **Quick Buff** tab is one table of every step (Remove Lesser Curse, buffs, mana gem, water, food, XP bonuses), top to bottom in the order Quick Buff does them. Drag a step by its dots (or use its up / down arrows) to move it; the step you hold lights up and the others glide out of the way. "Reset order" puts it back. The other settings are four tiles above the table, each with a picture of what it changes: Target button, Curse button and Lock to party frames are on / off, and Who gets buffs is Raid or Party. Point at Target button or Curse button and a sample slides out of the real box. Warriors and rogues never get Arcane Intellect. Click a number in the table for its slider. The theme is at the top of the page. The gold column is where you are now.
- Each row has **Solo**, **Group**, **Dungeon**, **PvE raid** and **PvP raid** (battleground) ticks (nothing ticked = off) and its setting in the same row: Arcane Brilliance at how many missing, how much water and food to keep. Armors and Amplify / Dampen Magic are pick one per column, so you can run Ice Armor solo and Mage Armor in dungeons. Amplify / Dampen Magic have a second Group tick for a group without a healer. Tick only Arcane Brilliance in a column to never cast single Arcane Intellect there.
- Once everyone has their buffs, it **conjures what you're low on**: the mana gems you ticked for where you are (biggest first), then water, then food. When everything is set it shows how much water, food and gems you carry, and the tooltip lists your supplies and reagents.
- Mana gems are ticked per gem like the buffs (only Ruby on by default). Water and food have the same ticks (on everywhere by default) and a number to keep (10 each by default, 0 turns one off). Reagents (Arcane Powder, Rune of Teleportation, Rune of Portals) are set on the Reminder tab.
- When you enter a capital city with a reagent below its amount, MageKit reminds you once to buy it (on screen and in chat). Turn it off on the Reminder tab or with `/magekit city off`.
- While you level, it then reminds you of **XP bonuses** (see below).
- In combat, if something was still to do, the box keeps showing what it would cast, greyed out with a lock and **In combat** under the name, and clicking does nothing until the fight ends (the game doesn't let addons change the button mid-fight, and Forever hides buffs in combat). All set stays as it is.

### Curse button

When someone in your group is cursed **in combat**, a purple button slides out at the end of the Quick Buff box by itself, where the target button is out of combat. It has the same size and the same slide as the target button.

- It shows the curse's icon. Click it to cast **Remove Lesser Curse** on the person who has it.
- Several people cursed: "+2" at the bottom right means two more. Remove the first curse and the next person comes up.
- The game itself draws the curses and moves the buttons, because it hides debuffs from addons in combat. MageKit doesn't know who is cursed.
- Someone out of range or dead is left out, also of the "+2", until you can help them. In a raid or battleground it covers everyone.
- Setting: "Curse button" on the Quick Buff tab, or `/magekit curses on|off`. `/magekit curses` prints what the game gives the button.
- Out of combat the button itself still removes curses, as before.

## XP bonus

Below max level, once your buffs and supplies are done, Quick Buff keeps your XP buffs up (at max level only the food, for its stats). One click uses the item:

- **Well Fed**: eats cooked food when Well Fed is missing (+5% XP from kills and the food's stats for 15 minutes). Food comes in groups, each with its own ticks: **Spell damage**, **Intellect**, **Spirit**, **Stamina** and **Other** (XP only). Of the groups you ticked it picks the food with the best stats for a mage (spell damage counts most, then Intellect, Spirit and Stamina), then the highest level food that gives Well Fed (a built-in list of about 100 foods, plus any food whose tooltip says so), so conjured food never counts. It waits while you are eating. **Food list** on that step opens a window with all of them: what Quick Buff eats next on top, a tab per group, a search box, and the level, stats and how many you carry for each. Shift-click a food to link it in chat. At max level it keeps working, but only with food whose stats help a mage (spell damage, Intellect, Spirit, Stamina). What only helps XP (Other food, sleeping bag, tent) has no ticks there; tick one to use it anyway (the tick is red, with a warning when you hover it).
- **Cozy Sleeping Bag**: uses it when its XP buff is missing and it is off cooldown.
- **Camp Tent** (off by default): at a campfire (you have Cozy Fire), places your tent when your rested XP is below 5% of a level and Boosted Rest isn't on you.

Hover the button to see which bonuses are up and why one can't be used now. Pick where each one is on (Solo / Group / Dungeon / PvE raid / PvP raid) on the **Quick Buff** tab, or turn them all on or off with `/magekit xp on|off`.

## Range

Shows how far your enemy target is as a yard band, in one of three styles (Range options page):

- **Range text**: a small glass label under your character, like `20-30 yd`.
- **Half ring**: a soft half ring under your character's feet with the band under it, pulsing when too close.
- **Half ring above**: the same half ring upside down over your character's head, with the band above it.
- **Show yards** off: no yards, only the color (a small colored box, or the bare ring). **Soft glow** off: no glow.

- **Colors by distance**: a table on the Range page, one row per distance with its color (default 0-8 blue, 8-30 green, 30-35 red, 35+ grey). Split any row in two with its + button (the new row gets its own color), step each end with the arrows (on the last row they move where it starts, like 35+), x joins a row with the next, click a color to change it.
- The game only tells addons whether a spell or interact check reaches, so edges step through the yards it can tell: 8, 28 and your spells' ranges (talents included).
- The half ring pulses when the target is within 8 yd.
- **Close range counts** (Range page > Close range): Frost Nova (8 yd, on by default and in every profile), Arcane Explosion (10 yd, on by default) and Cone of Cold (8 yd, counted all around you), each its own switch. With Arctic Reach 2/2 (9.6 yd) Frost Nova and Cone of Cold use the 10 yd check; at 1/2 (8.8 yd) they stay on 8. One small label shows the icon and the number of living enemies in range for each one you turned on, only when at least one is. Reads enemy nameplates, so turn those on (V). Moves with Move on screen.
- More steps: item range checks add 5, 10, 15, 20, 25, 30, 35, 40 and 45 yd (you don't need to carry the items).
- Range options page, top to bottom: **Show** checkboxes (Enable Range, Only in combat, Show yards, Soft glow), **Profiles** (Arcane, Fire, Frost set the colors and the close range counts in one click), **Look** (style pictures, Size, Move on screen, Reset position), **Close range** icon switches (Frost Nova, Arcane Explosion, Cone of Cold; a warning with [V] when enemy nameplates are off), **Colors by distance** ruler (0-45 yd: click a part for its color, + splits it, drag a gold diamond to move an end, mouse wheel steps it, right-click joins; a pin for every spell you know at its range). Every icon has a tooltip.

## Barrier

A curved bar beside your character while Ice Barrier, Mana Shield, Fire Ward or Frost Ward is up (Barrier.lua):

- **Outer line**: time left. **Boxes**: one per 100 damage the barrier can still take (the top box holds the rest; boxes always fill the full height), with the number and spell icon under it. Under them, the seconds left (red in the last 5 seconds).
- Look: smooth curved boxes (each one status bar cut to the curve by a mask), lighter toward the top, no glow; the time line is one smooth curved line, a faint track with the time still left bright and a dot at its tip (Media/ArcBand*.tga, ArcLine*.tga from `docs/media/magekit_barrier.py`).
- Sides: each barrier always shows on its own side of you (Barrier page, "Sides": Left / Right per barrier; Ice Barrier right and the others left at first). The two bars mirror each other. If two barriers set to the same side are up together, the second uses the other side. In combat Forever gives one secret total for both: it is drawn as layers (Ice Barrier always cracks first; otherwise the ward, or else the older one, is used up last) and neither bar shows a number then.
- Fire Ward orange, Frost Ward blue, the others the default color (each color can be changed).
- Classic has no absorb-left API, and Forever hides more (no combat log: registering it pops the "blocked" dialog; buffs unreadable in combat; secret numbers). Out of combat the bar reads the amount on the buff; in combat it draws `UnitGetTotalAbsorbs` (secret, straight into the status bars and alpha). Mana Shield is in neither: its full absorb minus a learned damage per soaked hit (`UNIT_COMBAT` flag `ABSORB`), learned per enemy and corrected after each fight from `C_DamageMeter`. Breaks in combat: the game's buff bar loses a button next to a hit.
- Animations: absorb eases down and flashes the emptied segments; a break or running out turns the bar red and shakes it, then fades.
- Barrier options page: Enable Barrier, one Barriers table (a row per barrier: side Left / Right and its own color, Reset colors), show number, show time left, size, Move on screen (also `/magekit barrier move`), reset position. `/magekit barrier` prints what the game tells it, `/magekit barrier debug` prints each hit.

## Arcane Blast

A slim Glass bar for your Arcane Blast stacks (ArcaneBlast.lua), for the WoW Forever Arcane Blast talent (stacks up to 4, 18 s from the first cast; later casts add a stack but don't reset the time):

- **Segments**: one per stack, from deep to light in the bar's color, the newest sweeping in. **Line**: time before the stacks drop; it turns orange, then red and blinks for the last few seconds (1-8, default 3). Big stack number on the left, seconds on the right (decimals under 10), a small mark on the line for your Arcane Blast cast time.
- **Style**: Straight (at first) or Curved: the same four segments and time line on the barrier bar's curve, on the left or right of your character, just outside the barrier bars. Each style keeps its own spot.
- Soft glow at 4 stacks. Optional Arcane Wrath icon (glows when ready; only when ready, or always with its cooldown swipe).
- Forever hides buffs in combat: the bar counts your own casts (`UNIT_SPELLCAST_SUCCEEDED`) and reads the real buff (400573) whenever it can to put the count and time right. Hidden on characters without Arcane Blast.
- Arcane Blast page: Enable Arcane Blast; when to show (with stacks, with stacks or in combat, always) and only in dungeons and raids; number, seconds, cast time mark, glows; warning time; sounds (4 stacks, warning, Arcane Wrath ready; all off at first); colors (Arcane, Frost, Fire, Fel, Gold, Mono or your own), style, size, for the straight bar the time line below / above, width and above the cast bar, for the curved one its side; Test (four casts and the whole countdown), Move on screen, Reset position. `/magekit blast` prints what the game tells it.

## Scrolls

Right-click an untranslated scroll ("Scroll: KWYJIBO", "Scroll: UPDOG" and the rest) in your bags to cast **Comprehend Scroll** on it (Scrolls.lua). No macro, no spellbook.

- Works with the default bags and with Baganator. Left-click and drag still work as usual. Out of combat only (the game doesn't let addons do it in combat); in combat your bags behave as normal.
- In Baganator, turn on **MageKit: Untranslated scrolls** under Baganator > Icon Corners for a scroll mark.
- The scroll's tooltip gets a "Right-click: Comprehend Scroll" line.
- Knows all 17 untranslated scrolls by item id (skill 1, 15, 50 and 175 tiers) and also catches any other item whose tooltip says a mage can decipher it.
- Scrolls page: Enable Scrolls, right-click on / off, tooltip hint, color, how many scrolls you carry, List in chat. `/magekit scrolls` lists them in chat.

## Trade

Water and food on the trade window, left of the game's Trade button (Trade.lua): **-** (water) **0/20** **+** and the same for food.

- **-** and **+** set how much to give, in stacks of 20, up to 6 stacks together. Remembered for the next trade; food starts at 0.
- The amount is the button. Each click does the next step: conjure until there is enough ("10/20"), **Put in**, and once everything is in the trade, **Accept**. Green: already in.
- Picks the best rank they can use at their level, and conjures that one. What is already in your bags is used first, your own included.
- The game needs a real click for each step, so it never conjures or accepts by itself. Out of combat only.
- Trade page: Enable Trade, with a picture and what it does. `/magekit trade on|off`.

## Spell Overlay

The retail-style spell activation overlay for mage procs (Overlay.lua): the game's own proc art left and right of your character (Presence of Mind above) while a proc is up. The art stays whole at its opacity; a brighter copy of it on top (the countdown layer) shrinks evenly toward its middle as the proc runs out until it's fully collapsed (like Spell Activation Overlay's visual countdown), then the proc is gone.

- Procs (WoW Forever): **Clearcasting** (Arcane Concentration), **Wit's End** (blue arcs), **Missile Barrage**, **Presence of Mind**, **Heating Up** (the art grows with each of its 3 stacks), **Fingers of Frost** (left side at 1 stack, both at 2), **Frozen target** (Frost Nova, Frostbite or Freeze on your target, for Shatter: frost art above you; in combat, when the game hides your target's debuffs, your own Frost Nova landing within 10 yards counts for 8 s). Hot Streak, Brain Freeze and Impact procs aren't in Forever.
- Looks like Spell Activation Overlay on Forever: each proc has its own spot (Clearcasting further out, Missile Barrage a bit out, Heating Up further in, smaller and greyer at 1-2 stacks), its own layer, no breathing (left out on purpose), fade in 0.2 s and out 0.1 s, the same strength in and out of combat.
- The art is the game's spell activation art (Forever ships it), by file id. Buttons: the game's bars, Bartender, Dominos and ElvUI.
- Since 1.6.6 the buff procs (Clearcasting, Wit's End, Missile Barrage, Presence of Mind, Fingers of Frost) are drawn by the game's own aura frame (Blizzard_AuraContainer, as Spell Activation Overlay does on Forever): the game sees the buff in combat too and shows the art with its real stacks and time left. Heating Up (it grows per stack), Frozen target, the samples and clients without that frame use MageKit's own art below.
- Forever hides buffs in combat. The proc is read from its buff whenever the game lets us; otherwise from the game's own spell alert / button glow events, a free Arcane Missiles (Barrage) or free damage spells (Clearcasting), an instant Fireball / Frostbolt (Presence of Mind), and Pyroblast's cast time against Fireball's (Heating Up stacks, so haste doesn't count). Casting the spell that spends a proc clears it at once. No combat log.
- Countdown: the end time comes from the buff (or your target's freeze) when the game shows it. In combat, when it's hidden, MageKit keeps the time it last read, or counts from when the proc came up at its usual length (Clearcasting, Wit's End, Missile Barrage, Fingers of Frost 15 s, Heating Up 20 s, again with each new stack; your Frost Nova 8 s). Presence of Mind has no timer. No number on the art and no button glow (both left out in 1.6.3).
- When the game already shows its own art for a proc, MageKit leaves that one to the game (switch).
- Spell Overlay page: Enable Spell Overlay; a switch per proc (grey = talent not learned); Heating Up from 1-3 stacks; art, countdown, only in combat, don't draw it twice; size, opacity, height; Test, Reset look. `/magekit overlay` prints what the game tells it, `/magekit overlay test` plays each proc.

## Portal ring

Open `/magekit` and drag the **MK Portals** icon from the Macros section to your action bar (or run `/magekit macros` and drag it from Character Macros).
Clicking it opens a round wheel in the middle of your screen with the teleports and portals you know: teleports inside, portals outside, city names around the edge.
Hover a spell to see its name and your rune count in the middle; spells you have no rune for are greyed out. Your Hearthstone sits in the center: click it to go home (it shows where, and the cooldown).
Click a spell to cast it. Esc, right-click, the center or the macro again closes the ring. It works out of combat only.

## Potion macros

**MK Health** and **MK Mana** sit next to it on the Macros tab. Each shows the icon and count of the best item in your bags, and one click uses it.

- **MK Mana**: your biggest mana gem (Ruby, Citrine, Jade, Agate), then your biggest mana potion.
- **MK Health**: your best Healthstone, then your biggest healing potion.

Gems and Healthstones are on a different cooldown from potions. Out of combat MageKit checks the cooldowns and puts whatever is ready first.
In combat the game doesn't let addons edit macros, so the button alternates: free item, potion, free item, potion.
You used the free item first, so its cooldown ends first. It starts over when combat ends.

## Welcome

The first time you log in with MageKit, a welcome window lists every feature: its icon, one line on what it does, an **On** switch and a **Settings** button that opens its tab. The main MageKit options page shows the same list. Each row has a picture of the feature in game. Open the window again with `/magekit welcome` or **Show welcome** on the options page.

After an update, a **What's new** scroll shows a picture and what changed, once (News.lua). Open it again with `/magekit news`. Every release adds its entry at the top of `News.LIST`; the tests fail without one.

Every tab has **Reset to defaults** at the top right: it puts only that tab's settings back. `/magekit reset` resets everything.

## Minimap button

A round button with the MageKit logo sits on the minimap edge. Left-click opens the options, right-click the welcome window; drag it around the edge. Turn it off on the main MageKit options page or with `/magekit minimap off`.

## Themes

A theme dresses up the Quick Buff bar: its colors, a strip on top, lights, falling bits and a small character. The rest of MageKit keeps its own look. Pick one at the top of the welcome window or at the top of the Quick Buff tab, or type `/magekit theme <name>`:

- **Default**: MageKit's own look.
- **Christmas** (on until you pick another): snow, a string of twinkling lights, falling flakes, a small snowman on the top right corner (see below) and icy colors.

The snowman likes attention:

- Hover: he waves. When the mouse is near, he looks at it.
- Click: his head rolls off and jumps back on. Five quick clicks make him dizzy and he falls apart, then builds himself up again.
- Right-click: he throws a snowball at the box. One in a hundred is golden and turns the whole box to gold for a while.
- All set: he throws his hat in the air and catches it.
- AFK: he sleeps until you are back.
- The lights: click a bulb for another color, right-click to turn it off or on (until you log out or reload). When all lights have one color, something happens on the box: embers for red, northern lights for green, stars for gold, a blizzard for blue. Turn all of them off and see what happens to the snowman.

In combat nothing moves, the lights go out and clicks go through him and the lights. To add a theme, see the notes at the top of `Themes.lua`.

## Options

`/magekit` opens the options. Every feature has its own tab under MageKit, and each tab starts with **Enable <feature>**, which turns that feature fully off:
Macros, Quick Buff, Reminder, Range, Barrier, Arcane Blast, Scrolls, Trade, Spell Overlay. The main MageKit page lists all the switches in one place.

- **Macros** (first tab): MK Portals, MK Health and MK Mana as icons to drag to your bars.
- **Quick Buff**: pin under party frames, then one table of every step (Remove Lesser Curse, buffs, mana gem, water, food, XP bonuses) with where each runs, and settings for all buffs.
- **Reminder**: how many of each reagent to carry; the capital reminder.

## Commands

`/magekit` opens the options page (also in Esc > Options > AddOns > MageKit, and the addons button by the minimap). `/magekit help` lists the commands. The main ones:

| Command | What it does |
| --- | --- |
| `/magekit welcome` | Open the welcome window again |
| `/magekit news` | What the last update brought |
| `/magekit minimap on\|off` | The MageKit button on the minimap (left-click options, right-click welcome, drag to move) |
| `/magekit theme <name>` | `default` or `christmas`: how MageKit looks |
| `/magekit anchor party\|free` | Pin under the bottom party frame, or move it yourself |
| `/magekit brilliance 3` | Use Arcane Brilliance when 3+ people need it (0 = never) |
| `/magekit armor mage\|ice\|frost\|off` | Which armor to keep up |
| `/magekit magic amplify\|dampen\|off` | Amplify / Dampen Magic on the group |
| `/magekit target on\|off` | The part of Quick Buff that buffs your target |
| `/magekit buffs` | What the game lets Quick Buff see on your group, for when it does nothing |
| `/magekit keep water 20` | Conjure or buy below this many: `water`, `food`, `powder`, `teleport`, `portal` (0 = off) |
| `/magekit foods` | Every buff food MageKit knows, with its stats and how many you carry |
| `/magekit xp on\|off` | XP bonus reminders (cooked food, sleeping bag, camp tent) while leveling |
| `/magekit range on\|off` | Show how far your enemy target is |
| `/magekit curses on\|off` | Quick Buff's curse button in combat (`/magekit curses` report) |
| `/magekit barrier on\|off` | Barrier bar for Ice Barrier, Mana Shield and wards |
| `/magekit blast on\|off` | Arcane Blast stacks bar (`/magekit blast move`, `/magekit blast test`) |
| `/magekit scrolls on\|off` | Right-click an untranslated scroll to comprehend it (`/magekit scrolls` lists them) |
| `/magekit trade on\|off` | Water and food on the trade window |
| `/magekit overlay on\|off` | Proc art around you with a countdown (`/magekit overlay test`, `/magekit overlay` report) |
| `/magekit city on\|off` | Remind you to buy low reagents when you enter a capital |
| `/magekit macros` | Create the MK Portals, MK Health and MK Mana macros |
| `/magekit macros on\|off` | Turn the three macros on or off |
| `/magekit portals` | Open the portal ring (what MK Portals does) |
| `/magekit reset` | Reset every setting and position (each tab also has its own Reset to defaults) |

Keybind: Esc > Options > Keybindings > AddOns > MageKit > Quick Buff.

## Tests

`tests/` checks what Quick Buff casts and on whom, against a stubbed game API in Lua 5.1: `pip install lupa`, then `python3 tests/run.py`. They run on every push and pull request. The folder is left out of the packaged addon.

## Install

Copy this `MageKit` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
