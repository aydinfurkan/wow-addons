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
- A player leaves the number as soon as their nameplate goes away. With the Full list box their row moves to a **Recently seen** section at the bottom of the list, dimmed and greyed, with their level and how long ago they left, and is removed after 30 seconds. Party sightings do the same when your group stops reporting them, keeping their orange name and "P" tag. Change that time (15 seconds to 5 minutes, or Off) with **Recently seen** in the settings.
- HordeSense keeps enemy nameplates switched on at their longest range, since nameplates are how it sees players.
- Full names (2.6.0): WoW Forever characters carry a surname and many share a first name, so players are shown and told apart by their full name ("Gorzak Skull"), in the list, the blacklist, group sightings, the history and the graveyard. Group members on an older HordeSense still send first names only; those match by first name.

## Group spotting

Addons are allowed to read *your own* map position. So every party or raid member running HordeSense sends the Horde players their nameplates see, together with where they are standing. Everyone else gets:

- the players they see added to your counter, with a small orange "+N" saying how many of them came from your group (hover for who saw whom),
- in the Full list box, a row for each of them with class icon, level, health bar, an orange name and a "P" tag,
- a bell toll for each new party sighting (**Party spots a Horde player** in the Alerts settings, on by default; pick another sound there). Turned off, party sightings are silent, including the KOS banner for a blacklisted player your party spots,
- an orange marker on the minimap at the spotter's position, which is within about 40 yards of the Horde player. Markers past the minimap's edge sit on the rim.

Hover the counter to see which group members run HordeSense and are sharing with you. Sightings go to your party/raid only (not your guild), update every second when something changes, and expire after 10 seconds. Sightings from another zone are listed in the tooltip but not counted. Both sending and showing can be turned off in the settings.

## Blacklist (kill on sight)

Keep a list of Horde players you never want to miss:

- **Add someone:** right-click their row in the HordeSense list (the player you target at the top too) and pick "Add to blacklist", type `/hs bl add Name`, or `/hs bl add` with them targeted. A box asks for an optional note ("camped me at Crossroads"). `/hs bl add Name some note` adds them with that note straight away. Remove them the same ways (`/hs bl remove Name`). An entry is the player's full name and matches only that player; to type one with a note, put the name in quotes: `/hs bl add "Gorzak Skull" some note`. A first name alone (and every entry saved before 2.6.0) matches every player with that first name.
- **KOS warning:** when a blacklisted player comes near you, a banner says "KOS: Gorzak (Rogue 60) is nearby" with your note under it, a chat line repeats it, and its own sound plays. Turn it off or pick another sound (or None) in the options. Their row in the list gets a red skull either way.
- **Blacklist page:** Options > AddOns > HordeSense > Blacklist lists every player with your note, when you last saw them (and where) and how many times. Edit notes, remove players or clear the list there. The list is saved per account, so all your characters share it.
- **Your group:** when a party or raid member running HordeSense spots a player on your blacklist, you get the KOS warning too ("spotted by ..."). "Send my list to group" (or `/hs bl send`) offers your list to your party/raid; each member gets a popup and chooses to accept or ignore it. Accepting adds the players they don't have yet and keeps their own notes. Nothing goes to your guild or public channels.

## Graveyard

`/hs gy`, Shift + left-click on the counter, or "Open graveyard" in the options opens a pixel-art graveyard of every Horde player you fought, labelled **kills/deaths** (green/red). It grows with you: the players you fought most stand as big named graves at the front, the next ones as smaller graves behind them, then tiny graves, then a sea of class-coloured dots running back to the fence. A young graveyard is a few big graves; an old one is a crowd. Each named and half-size grave has its class beside it: a sword for warriors, a staff for mages, a bow for hunters, daggers for rogues, a totem for shamans, a holy symbol for priests, a fel skull for warlocks, antlers for druids, a hammer for paladins. Players who beat you more often than you beat them get a red-eyed ghost. Hover any grave for level, class, killing blows, assists, deaths, last fight and zone; right-click it for a blacklist note.

- The header is your score: level, kills, deaths, assists and your KDA ((kills + assists) / deaths), plus Visit.
- The gate swings open when you hover it. Click it to list everyone you fought: **Kills** and **Killed by**, 10 players a page, with < > buttons or the mouse wheel to turn pages, and Back to return to the graveyard.
- To visit someone's graveyard, open the leaderboard (Ctrl + left-click on the counter) and click their name: you see their totals, their 250 most fought players and everyone else as dots. Players you both fought get a gold star. **Back** returns to your own graveyard, and the candle button leaves a candle by their gate. Anyone running HordeSense can visit yours, no permission needed, and a candle only counts from someone who just visited. When the owner is offline you see the copy saved on your last visit (your last 20 visits are kept), or, if you never visited, an empty graveyard with their leaderboard totals; the name shows "saved" or "offline" and how old it is.
- Ctrl + mouse wheel resizes the window.
- Levels 1 to 100 rise with your kills including assists: level L needs L x L kills (4 kills for level 2, 100 for level 10, 2,500 for level 50, 10,000 for level 100). Every 10th level starts a new era that changes the whole graveyard. Each other level adds something new. What you unlocked since you last looked appears when you open the graveyard; what it is stays a surprise. Click to skip the show.

The totals count only the kills and deaths HordeSense saw, so they won't match the game's honorable kills.

Each character has its own graveyard, totals and rating (2.7.0). Before 2.7.0 they were shared by the whole account, so an alt showed the main's kills. Those older totals belong to one character: the first time each character logs in, a box asks "Are they this character's?" Pick **Yes, mine** on the character that earned them and they are added to it; **No** keeps that character at its own count. `/hs claim` asks again.

How kills and deaths are counted: WoW Forever doesn't let addons read the combat log, so HordeSense uses the signals other Forever PvP addons use. A kill is your (or your pet's) killing blow from the game's kill event; the "X dies, honorable kill" message; the honorable-kill counter going up while a Horde player is seen dying nearby (an assist); or, as a last resort, a Horde player you were targeting who drops dead in front of you (dead for 3 seconds, so Feign Death doesn't count). A death goes to whoever landed the killing blow in the game's death recap (a mob or a fall counts for nobody); if the recap can't be read, to the one Horde player who had you targeted in the last 6 seconds, and to nobody if several did. Kills out of sight can still be missed. `/hs gy debug` prints each of these signals in chat as they happen, to see which ones your client gives. Turn counting off in the options.

## Leaderboard

`/hs lb`, Ctrl + left-click on the counter, or "Open leaderboard" in the options ranks HordeSense users. **Everyone** (the default) shows every HordeSense user on your realm and faction it has heard of; **Guild & friends** shows only your guild, your friends list, and people you grouped with in the last 7 days. "You: #12 of 318" at the bottom jumps to your page. Tabs sort by **Rating** (below), **Kills** (kills including assists, as in the graveyard), **K/D** (players with fewer than 10 fights go last) and **Graveyard** level. Hover a name for killing blows, assists, deaths and when they were last heard; click it to visit their graveyard.

Addons have no server, so each HordeSense user sends its own totals in one short addon message: to the guild and group when it logs in and when its totals change (once a minute at most), and as a whisper to online friends when it logs in, when a friend comes online and when you open the board. Totals are saved, so offline players stay on the board for 30 days. Only players running HordeSense 2.3.0 or later show up. Turn off "Share my kills and deaths" in the options to stop sending yours.

Rating (2.5.0): one number, like an MMR, that orders the first tab. Everyone starts at 1000. The level gap stands in for how strong the enemy is: a kill on someone your level gives +15 and a death to them costs 15; a kill on someone 5 levels higher gives +26, one on someone 5 lower only +4, and dying to someone 5 lower costs 26. An assist gives half a kill's points, a hidden (skull) level counts as 10 above you, gray targets give nothing, and killing the same player a 3rd or 4th time within an hour gives half, then nothing. Your first 10 fights count double. Tiers: Bronze, Silver (900), Gold (1100), Platinum (1300), Diamond (1500), Champion (1750). Your starting rating is worked out once from your graveyard, using your level now. Players on older versions show "-" and sort last.

Realm-wide (2.4.0): HordeSense joins a hidden chat channel, HordeSenseBoard, kept out of your chat windows. Your totals go there when you log in, when they change (every 5 minutes at most) and every 30 minutes. When you log in, one other user sends you the best players it knows (up to 60), so the board fills in without everyone answering at once. Chat channels are per realm and faction, so the board is too: it can't reach other realms. If the server doesn't pass addon messages through chat channels, the same lists still travel through guilds, so the board fills in more slowly. `/hs lb status` says which is happening. Anyone can claim any numbers (there is no server to check them). Players on 2.3.0 are never passed on, and turning off "Realm-wide leaderboard" leaves the channel and keeps your totals to guild, friends and group.

## History

Options > AddOns > HordeSense > History (or `/hs history`) lists every Horde player you met, newest first: when, where, their level and class. Meeting the same player again after a minute away is a new line. The last 1,000 are kept, 50 per page (Previous/Next), and shared by all your characters. Blacklisted players have a red skull, and each line has a button to add that player to your blacklist (or remove them). "Clear history" empties it without touching the blacklist.

## Settings

Open Options > AddOns > HordeSense (or `/hs config`, or right-click the counter): turn the addon on or off, the sound on or off, group sharing on or off, lock the counter, hide it while no Horde players are nearby (off by default), hide everything in dungeons and raids (on by default), hide everything in towns and inns, meaning rest areas and sanctuaries (on by default; for small towns the game does not flag, see Quiet places), choose its size and icon, reset its position, or fire a test alert or a test group sighting. Drag the counter to move it.

## Quiet places

HordeSense pauses by itself in rest areas (cities, inns) and sanctuaries, because those are the only places the game points out to an addon. A small town without an inn, or a neutral town, looks like open land to it. Mark those yourself:

- `/hs quiet` while standing there marks the place (the name under the minimap) as quiet. HordeSense pauses there from then on: no counter, list, alerts or sharing, the same as in a town. `/hs quiet` again takes it off. A spot inside the town with a name of its own (an inn, a keep) is a place of its own: mark it too, or mark the zone.
- `/hs quiet zone` does the same for the whole zone you are in.
- `/hs quiet list` shows your quiet places, `/hs quiet clear` empties the list.

The list is saved per account. It uses the names your game shows, so it does not carry over to another game language. While paused, kills and deaths are not recorded in the graveyard either, as in towns.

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
- `/hs gy` opens the graveyard
- `/hs lb` opens the leaderboard, `/hs lb status` says whether the realm channel works
- `/hs history` opens the history page
- `/hs claim` asks again whether the kills counted before 2.7.0 are this character's
- `/hs bl` opens the blacklist page; `/hs bl add [Name or "First Surname"] [note]`, `/hs bl remove [Name]`, `/hs bl list`, `/hs bl send`, `/hs bl clear`
- `/hs quiet` pauses HordeSense in the place you stand in (again to undo); `/hs quiet zone`, `/hs quiet list`, `/hs quiet clear`
- `/hs faction alliance` (or `horde`) changes which faction to warn about

## Install

Copy the `HordeSense` folder into `World of Warcraft/_classic_era_/Interface/AddOns/` (or the AddOns folder of your WoW Forever install), then restart the game.

## Releasing

HordeSense is released from the [wow-addons](https://github.com/aydinfurkan/wow-addons) repository. Bump `## Version:` in `HordeSense.toc` and push to `main`: the release workflow (`.github/workflows/release.yml`) zips this folder, uploads it to CurseForge project 1842025 (`## X-Curse-Project-ID`) and tags the commit `hordesense-v<version>`. A version that already has its tag is never uploaded again. The workflow needs the `CF_API_KEY` (or `CF_API_TOKEN`) repository secret; never commit it.

## Tests

`tests/` holds a smoke test that loads the addon in Lua 5.1 against a stubbed game API and checks the blacklist, KOS alerts, list sharing, history and settings. Run it with `pip install lupa` and then `python3 tests/run.py`; it loads the files in `.toc` order. GitHub runs it on every push and pull request (`.github/workflows/tests.yml`). The folder is left out of the packaged addon.
