# HordeSense CurseForge page

- Description: [../HordeSense.md](../HordeSense.md). Images point at the CurseForge gallery uploads.
- Summary (the one line under the title): Warns you with a sound and a live counter when Horde players come near, shares sightings with your group, and ranks your guild by kills.

## Gallery

| File | Title | Description |
| --- | --- | --- |
| (existing) 2-alert-box.png | Alerts and counter | A sound and a live counter when Horde players come near. |
| (existing) 1-share-sightings.png | Group spotting | See what your party sees. |
| (existing) 3-group-targets.png | Group targets | Who your group is targeting. |
| 05-leaderboard.jpg | Leaderboard | Ctrl + left-click the counter to see your guild, friends and group ranked by kills. |

## Re-rendering

`node gallery.js /tmp/out` writes the PNGs (1920 x 1080, needs Playwright), then convert to JPG.
