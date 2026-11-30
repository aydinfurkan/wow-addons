# HordeSense

![HordeSense logo](media/logo.png)

A World of Warcraft addon for WoW Forever (and other Classic-era clients) that tells you when Horde players are near you. It plays a raid-warning sound when a new one shows up and keeps a small counter under your minimap: a Horde banner and the number of Horde players near you (hover it for their names).

## What it can and can't do

Blizzard does not let addons see where enemy players are, and WoW Forever's client also blocks addons from measuring where an enemy nameplate sits on screen. So no addon can put an enemy on the minimap there. What an addon *can* see is which enemy nameplates the game has loaded. That covers everyone within nameplate range (up to about 41 yards, even behind you). HordeSense counts those players.

- The counter turns red while Horde players are near and green when nobody is. Hover it for names. Pick its height (20 to 56 px) in the settings.
- Background (in settings): Dark, Tooltip, Stone, Marble or None behind the list. Box corners are rounded.
- Box type (in settings): **Count only**, **Count and levels** (like 15, 20 (2), 30, 32 in the game's level colours) or **Levels, classes, targets** (a roster by level and class).
- With the Levels, classes, targets box, every nearby enemy is a row with a health bar, level, name and class. Enemies you or your party are targeting go on top with a red badge counting how many of you target them; click a row to target that player (through their nameplate, since WoW Forever blocks targeting enemies by name). The game only lets addons set up click-to-target out of combat, so in combat each row keeps its nameplate, and players who appear mid-fight or have no nameplate get a plain row.
- A player drops off the bar as soon as their nameplate goes away.
- HordeSense keeps enemy nameplates switched on at their longest range, since nameplates are how it sees players.

## Guild and group spotting

Addons are allowed to read *your own* map position. So every guild or group member running HordeSense sends the Horde players their nameplates see, together with where they are standing. Everyone else gets:

- a small orange "+N" next to the counter (hover for who saw whom),
- an orange marker on the minimap at the spotter's position, which is within about 40 yards of the Horde player. Markers past the minimap's edge sit on the rim.

Sightings expire after 10 seconds. Both sending and showing can be turned off in the settings.

## Settings

Open Options > AddOns > HordeSense (or `/hs config`, or right-click the counter): turn the addon on or off, the sound on or off, guild sharing on or off, lock the counter, choose its size and icon, reset its position, or fire a test alert. Drag the counter to move it.

## Commands

- `/hs` shows status and help
- `/hs on` / `/hs off`
- `/hs sound` toggles the sound
- `/hs chat` toggles a chat line for each new player
- `/hs config` opens the settings panel
- `/hs test` shows a fake alert so you can see how it looks
- `/hs faction alliance` (or `horde`) changes which faction to warn about

## Install

Copy the `HordeSense` folder into `World of Warcraft/_classic_era_/Interface/AddOns/` (or the AddOns folder of your WoW Forever install), then restart the game.

## Releasing

Pushing a tag such as `v1.0.0` runs the GitHub Action in `.github/workflows/release.yml`, which packages the addon and uploads it to CurseForge. It needs:

1. The CurseForge project ID in `HordeSense.toc` (`## X-Curse-Project-ID`, currently 1842025).
2. A CurseForge API token saved as the `CF_API_KEY` repository secret (never commit it).
