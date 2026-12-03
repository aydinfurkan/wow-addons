# HordeSense

![HordeSense logo](media/logo.png)

A World of Warcraft addon for WoW Forever (and other Classic-era clients) that tells you when Horde players are near you. It plays a raid-warning sound when a new one shows up and keeps a small counter under your minimap: a Horde banner and the number of Horde players near you (hover it for their names).

## What it can and can't do

Blizzard does not let addons see where enemy players are, and WoW Forever's client also blocks addons from measuring where an enemy nameplate sits on screen. So no addon can put an enemy on the minimap there. What an addon *can* see is which enemy nameplates the game has loaded. That covers everyone within nameplate range (up to about 41 yards, even behind you). HordeSense counts those players.

- The counter turns red while Horde players are near and green when nobody is. Hover it for names. Pick its height (20 to 56 px) in the settings.
- Background (in settings): Dark, Tooltip, Stone, Marble or None behind the list. Box corners are rounded.
- Box type (in settings): **Count only** or **Full list** (one row per player with class icon, level and health).
- Dead players are greyed out with a skull and left out of the number.
- Animations: the panel edge flashes red when a new Horde player shows up, the number pops when the count goes up, new rows fade in, and rows pulse when that enemy is under 25% health.
- Options: shake the number at +10 (on by default) and a breathing background that pulses in the number's colour (off by default).
- The number takes the game's level colour (grey, green, yellow, orange, red) of the highest-level enemy near you, and shakes every 5 seconds at +10 or unknown level.
- With the Full list box, every nearby enemy is a row with a health bar, level, name and class. Horde players (and their pets) you or your party are targeting go on top; mobs and NPCs are left out with a red badge counting how many of you target them (hover for who). The rows can't be clicked to target: WoW Forever blocks addons from targeting enemy players.
- A red number beside an enemy player's nameplate shows how many of you and your group have them targeted (turn it off in the options).
- When a Horde player targets you, a red "TARGETED BY name (class level)" banner shows in the upper middle of the screen with a raid-warning sound and fades after a few seconds. The same player raises it at most once every 30 seconds.
- An eye with a number on the counter shows how many Horde players are targeting you right now, and the same eye appears after the name on their row in the list. Only players the game lets addons look at count (enemy nameplates, your target, focus and mouseover), so a stealthed player won't show. Each of these two has its own switch in the options.
- A player leaves the number as soon as their nameplate goes away. With the Full list box their row moves to a **Recently seen** section at the bottom of the list, dimmed and greyed, with their level and how long ago they left, and is removed after 1 minute. Party sightings do the same when your group stops reporting them, keeping their orange name and "P" tag. Change that time (15 seconds to 5 minutes, or Off) with **Recently seen** in the settings.
- HordeSense keeps enemy nameplates switched on at their longest range, since nameplates are how it sees players.

## Group spotting

Addons are allowed to read *your own* map position. So every party or raid member running HordeSense sends the Horde players their nameplates see, together with where they are standing. Everyone else gets:

- the players they see added to your counter, with a small orange "+N" saying how many of them came from your group (hover for who saw whom),
- in the Full list box, a row for each of them with class icon, level, health bar, an orange name and a "P" tag,
- a bell toll for each new party sighting (**Party spots a Horde player** in the Alerts settings, on by default; pick another sound there). Turned off, party sightings are silent, including the KOS banner for a blacklisted player your party spots,
- an orange marker on the minimap at the spotter's position, which is within about 40 yards of the Horde player. Markers past the minimap's edge sit on the rim.

Hover the counter to see which group members run HordeSense and are sharing with you. Sightings go to your party/raid only (not your guild), update every second when something changes, and expire after 10 seconds. Sightings from another zone are listed in the tooltip but not counted. Both sending and showing can be turned off in the settings.

## Blacklist (kill on sight)

Keep a list of Horde players you never want to miss:

- **Add someone:** right-click their row in the HordeSense list and pick "Add to blacklist", type `/hs bl add Name`, or `/hs bl add` with them targeted. A box asks for an optional note ("camped me at Crossroads"). `/hs bl add Name some note` adds them with that note straight away. Remove them the same ways (`/hs bl remove Name`).
- **KOS warning:** when a blacklisted player comes near you, a banner says "KOS: Gorzak (Rogue 60) is nearby" with your note under it, a chat line repeats it, and its own sound plays. Turn it off or pick another sound (or None) in the options. Their row in the list gets a red skull either way.
- **Blacklist page:** Options > AddOns > HordeSense > Blacklist lists every player with your note, when you last saw them (and where) and how many times. Edit notes, remove players or clear the list there. The list is saved per account, so all your characters share it.
- **Your group:** when a party or raid member running HordeSense spots a player on your blacklist, you get the KOS warning too ("spotted by ..."). "Send my list to group" (or `/hs bl send`) offers your list to your party/raid; each member gets a popup and chooses to accept or ignore it. Accepting adds the players they don't have yet and keeps their own notes. Nothing goes to your guild or public channels.

## History

Options > AddOns > HordeSense > History (or `/hs history`) lists every Horde player you met, newest first: when, where, their level and class. Meeting the same player again after a minute away is a new line. The last 1,000 are kept, 50 per page (Previous/Next), and shared by all your characters. Blacklisted players have a red skull, and each line has a button to add that player to your blacklist (or remove them). "Clear history" empties it without touching the blacklist.

## Settings

Open Options > AddOns > HordeSense (or `/hs config`, or right-click the counter): turn the addon on or off, the sound on or off, group sharing on or off, lock the counter, hide it while no Horde players are nearby (off by default), hide everything in dungeons and raids (on by default), choose its size and icon, reset its position, or fire a test alert or a test group sighting. Drag the counter to move it.

## Commands

- `/hs` shows status and help
- `/hs on` / `/hs off`
- `/hs sound` toggles the sound
- `/hs chat` toggles a chat line for each new player
- `/hs config` opens the settings panel
- `/hs test` shows a fake alert so you can see how it looks
- `/hs test party` shows a fake group sighting
- `/hs test targeted` shows a fake "targeted by" banner and eye
- `/hs test kos` shows a fake KOS banner
- `/hs test blacklist` and `/hs test history` add sample players to those pages (run again to remove them)
- `/hs history` opens the history page
- `/hs bl` opens the blacklist page; `/hs bl add [Name] [note]`, `/hs bl remove [Name]`, `/hs bl list`, `/hs bl send`, `/hs bl clear`
- `/hs faction alliance` (or `horde`) changes which faction to warn about

## Install

Copy the `HordeSense` folder into `World of Warcraft/_classic_era_/Interface/AddOns/` (or the AddOns folder of your WoW Forever install), then restart the game.

## Releasing

Pushing a tag such as `v1.0.0` runs the GitHub Action in `.github/workflows/release.yml`, which packages the addon and uploads it to CurseForge. It needs:

1. The CurseForge project ID in `HordeSense.toc` (`## X-Curse-Project-ID`, currently 1842025).
2. A CurseForge API token saved as the `CF_API_KEY` repository secret (never commit it).

## Tests

`tests/` holds a smoke test that loads the addon in Lua 5.1 against a stubbed game API and checks the blacklist, KOS alerts, list sharing, history and settings. Run it with `pip install lupa` and then `python3 tests/run.py`. The folder is left out of the packaged addon.
