# HordeSense

![HordeSense logo](media/logo.png)

A World of Warcraft addon (built for WoW Forever / Classic-era clients) that warns you when a Horde player is near you: it plays a raid-warning sound and puts a red dot on the minimap in the direction of every Horde player whose nameplate the game shows you. HordeSense keeps enemy nameplates switched on (at their longest range) so you don't have to target anyone.

## What it can and can't do

Blizzard does not let addons read the map position of enemy players, so no addon can place an exact dot for a Horde player at their real spot on the minimap. HordeSense gets as close as the game allows:

| Source | Range | What you get |
| --- | --- | --- |
| Enemy nameplates | nameplate range (up to 41 yards) | sound and a red dot in their estimated direction |
| Target / mouseover | wherever you click or hover | sound (plus a dot if their nameplate is showing) |

The combat log is not available to addons on WoW Forever's client, so it isn't used.

The direction dot is worked out from where the nameplate sits on your screen, so it is an estimate, and it assumes your camera is behind your character. Distance is not available, so the dot sits at a fixed distance from the centre. When a Horde player's nameplate leaves the screen (they're behind you), their dot stays at the last known direction and fades out over 8 seconds.

## Settings

Open Options > AddOns > HordeSense (or type `/hs config`) to turn the addon or its sound on and off, switch between warning about Horde or Alliance players, and fire a test alert.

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
