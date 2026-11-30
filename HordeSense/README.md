# HordeSense

![HordeSense logo](media/logo.png)

A World of Warcraft addon (built for WoW Forever / Classic-era clients) that warns you when a Horde player is near you: it plays a raid-warning sound and puts a red dot on the minimap in the direction of every Horde player whose nameplate the game shows you. HordeSense keeps enemy nameplates switched on (at their longest range) so you don't have to target anyone.

## What it can and can't do

Blizzard does not let addons read where enemy players are, and on WoW Forever's client it also blocks addons from measuring where an enemy nameplate sits on screen. So HordeSense can tell you *who* is near, but not *where*:

- Every Horde player whose nameplate the game has loaded (up to about 41 yards, even behind you) gets a red dot on a small ring around your arrow. Hover a dot to see their name.
- A dot stays for 8 seconds after the player leaves nameplate range, fading out.
- The dot's place on the ring is not their direction. On clients that allow measuring nameplates, HordeSense points the dot in their estimated direction instead.

HordeSense keeps enemy nameplates switched on (at their longest range), since nameplates are how it sees players.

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
