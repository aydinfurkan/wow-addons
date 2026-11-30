# HordeSense

![HordeSense logo](media/logo.png)

A World of Warcraft addon for WoW Forever (and other Classic-era clients) that tells you when Horde players are near you. It plays a raid-warning sound when a new one shows up and keeps a small counter bar under your minimap: how many Horde players are near and who.

## What it can and can't do

Blizzard does not let addons see where enemy players are, and WoW Forever's client also blocks addons from measuring where an enemy nameplate sits on screen. So no addon can put an enemy on the minimap there. What an addon *can* see is which enemy nameplates the game has loaded. That covers everyone within nameplate range (up to about 41 yards, even behind you). HordeSense counts those players.

- The bar turns red and pulses while Horde players are near, and lists up to three names (hover it for the full list).
- A player drops off the bar as soon as their nameplate goes away.
- HordeSense keeps enemy nameplates switched on at their longest range, since nameplates are how it sees players.

## Guild and group spotting

Addons are allowed to read *your own* map position. So every guild or group member running HordeSense sends the Horde players their nameplates see, together with where they are standing. Everyone else gets:

- "+N spotted by guild" on the bar (hover for who saw whom),
- an orange marker on the minimap at the spotter's position, which is within about 40 yards of the Horde player. Markers past the minimap's edge sit on the rim.

Sightings expire after 10 seconds. Both sending and showing can be turned off in the settings.

## Settings

Open Options > AddOns > HordeSense (or type `/hs config`, or right-click the bar) to turn the addon, its sound or its chat lines on and off, count Alliance instead of Horde, hide the bar when nobody is near, lock or reset the bar, and fire a test alert. Drag the bar to move it.

## Commands

- `/hs` shows status and help
- `/hs on` / `/hs off`
- `/hs sound` toggles the sound
- `/hs config` opens the settings panel
- `/hs test` shows a fake alert so you can see how it looks
- `/hs faction alliance` (or `horde`) changes which faction to warn about

## Install

Copy the `HordeSense` folder into `World of Warcraft/_classic_era_/Interface/AddOns/` (or the AddOns folder of your WoW Forever install), then restart the game.

## Releasing

Pushing a tag such as `v1.0.0` runs the GitHub Action in `.github/workflows/release.yml`, which packages the addon and uploads it to CurseForge. It needs:

1. The CurseForge project ID in `HordeSense.toc` (`## X-Curse-Project-ID`, currently 1842025).
2. A CurseForge API token saved as the `CF_API_KEY` repository secret (never commit it).
