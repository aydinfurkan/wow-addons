**One button for every mage chore on WoW Forever: buffs, conjuring, XP bonuses and portals.**

![MageKit overview](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/01-overview.jpg)

## At a glance

- **Quick Buff**: one click or keybind casts your next missing buff on the right person.
- **Arcane Brilliance** for parties and raids, group by group.
- **Conjuring**: makes mana gems, water and food when you run low, then shows **All set**.
- **XP bonus**: keeps Well Fed, your sleeping bag and your camp tent up while you level.
- **Portal ring**: every teleport and portal you know in one wheel, with your Hearthstone in the middle.
- **MK Health and MK Mana**: one macro each that uses your best gem, Healthstone or potion.

## Quick Buff

Press one key over and over and everyone gets buffed: MageKit picks the next missing buff and the person who needs it.

- Sits right under your party frames, as wide as they are, and follows them as people join or leave.
- Shows the spell and the target. The small box under it shows what comes next.
- Covers **Arcane Intellect**, your armor (Mage, Ice or Frost Armor) and, if you want, **Amplify** or **Dampen Magic** and your target outside the group.
- Low-level players get the highest rank they can take. A buff with less than 5 minutes left counts as missing.
- Hover it to see who is missing what, and who is out of range.

![Quick Buff](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/02-quick-buff.jpg)

## Parties and raids

When enough of your party needs Arcane Intellect, Quick Buff casts **Arcane Brilliance** instead.

- You choose how many people make it worth it (3 by default). It needs Arcane Powder in your bags.
- In a raid it goes group by group: the group with the most people missing it is next.
- Tick only Arcane Brilliance for a situation and it never casts single Arcane Intellect there.

![Parties and raids](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/03-raid-brilliance.jpg)

## Conjure and supplies

Once everyone has their buffs, the same button conjures what you are low on: mana gem, then water, then food.

- When there is nothing left to do the box turns green and says **All set**, with your gem, water and food counts under it.
- Click Gem, Water or Food on that strip to conjure more of it.
- Hover it to see every supply and reagent you carry against the amount you want to keep.
- Walk into a capital low on Arcane Powder, Rune of Teleportation or Rune of Portals and MageKit reminds you to buy them, once per visit.

![Conjure and supplies](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/04-conjure-all-set.jpg)

## XP bonus

Below max level, once your buffs and supplies are done, Quick Buff keeps your XP bonuses up.

- **Well Fed**: eats the best cooked food in your bags (+5% XP from kills). Conjured food never counts.
- **Cozy Sleeping Bag**: uses it when its buff is missing and it is off cooldown.
- **Camp Tent** (off by default): at a campfire, places your tent when your rested XP is low.
- Turn each one on for Solo, Group, Dungeon or Raid.

![XP bonus](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/05-xp-bonus.jpg)

## Portal ring

Click the **MK Portals** macro and a ring with every teleport and portal you know opens in the middle of your screen.

- Teleports inside, portals outside, city names around the edge.
- Hover a spell to see its name and your rune count. Spells you have no rune for are greyed out.
- Your Hearthstone sits in the center, with where it takes you and its cooldown.
- Esc, right-click or the macro again closes it.

![Portal ring](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/06-portal-ring.jpg)

## Options

Set it up once for each situation: Solo, Group, Dungeon and Raid.

- **Buffs**: tick each buff per situation. Run Ice Armor solo and Mage Armor in dungeons, for example.
- **Order**: drag the steps to choose what Quick Buff does first.
- **Supplies**: how much water, food, gems and reagents to keep (0 turns one off).
- **XP bonus**: where each XP bonus is on.

![Options](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/07-options.jpg)

## Macros

Drag them from the options page to your action bar. Each one shows the icon and count of what it will use.

- **MK Mana**: your biggest mana gem, then your biggest mana potion.
- **MK Health**: your best Healthstone, then your biggest healing potion.
- **MK Portals**: opens the portal ring.

![Macros and reminders](https://raw.githubusercontent.com/aydinfurkan/wow-addons/main/docs/curseforge/magekit/08-macros-city.jpg)

## Getting started

1. Install with the CurseForge app, or copy the `MageKit` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
2. Log in on your mage. Quick Buff appears under your party frame (or your player frame when solo).
3. Bind a key: Esc > Options > Keybindings > AddOns > MageKit > Quick Buff.
4. Right-click the button for options, and drag the macros to your action bar.

## Commands

| Command | What it does |
| --- | --- |
| `/magekit` | Open the options |
| `/magekit portals` | Open the portal ring |
| `/magekit macros` | Create the MK Portals, MK Health and MK Mana macros |
| `/magekit brilliance 3` | Arcane Brilliance when 3 or more need it (0 = never) |
| `/magekit keep water 20` | Conjure or buy below this many: water, food, powder, teleport, portal |
| `/magekit xp on` / `off` | XP bonus reminders |
| `/magekit city on` / `off` | Reagent reminder in capitals |
| `/magekit reset` | Reset settings and position |

`/magekit help` lists the rest.

## Good to know

- In combat, if something is still to do, the box says **In combat** and waits. The game doesn't let addons change the button mid-fight, and Forever hides buffs in combat.
- Shift+drag moves the button anywhere. Tick "Pin under party frames" to put it back.
- In combat the macros can't be rewritten, so MK Health and MK Mana alternate: free item, potion, free item, potion.

## Feedback

Found a bug or have an idea? Leave a comment here or open an issue on [GitHub](https://github.com/aydinfurkan/wow-addons).
