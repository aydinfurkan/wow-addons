// Renders HordeSense CurseForge gallery images (1920x1080) from HTML mockups.
// node gallery.js <outdir> [name-prefix]   (needs Playwright), then convert to JPG.
const { chromium } = require('playwright');
const fs = require('fs');
const OUT = process.argv[2] || 'out';
fs.mkdirSync(OUT, { recursive: true });

const CSS = `
* { box-sizing: border-box; margin: 0; padding: 0; }
body { width: 1600px; height: 900px; overflow: hidden; font-family: 'Liberation Sans', Arial, sans-serif; color: #eee;
  background: radial-gradient(ellipse at 30% 40%, #3a1414 0%, #1c0b0b 55%, #0c0505 100%); }
.wrap { position: absolute; inset: 0; display: flex; }
.scene { position: relative; width: 980px; height: 900px; overflow: hidden; border-right: 2px solid #b88f42;
  background: radial-gradient(ellipse at 50% 30%, #4c5d35 0%, #2f3b20 50%, #161c0f 100%); }
.text { flex: 1; padding: 90px 60px 60px 56px; display: flex; flex-direction: column; }
.kicker { color: #ff8a7a; font-size: 20px; letter-spacing: 3px; text-transform: uppercase; margin-bottom: 18px; }
h1 { font-family: 'Liberation Serif', Georgia, serif; color: #ffd100; font-size: 54px; line-height: 1.08; margin-bottom: 30px;
  text-shadow: 0 2px 0 #000, 0 0 24px rgba(255,209,0,.25); }
ul { list-style: none; }
li { font-size: 24px; line-height: 1.38; color: #ddd; margin-bottom: 20px; padding-left: 30px; position: relative; }
li::before { content: ''; position: absolute; left: 2px; top: 11px; width: 11px; height: 11px; transform: rotate(45deg);
  background: #e0453a; box-shadow: 0 0 8px #e0453a; }
li b { color: #fff; }
.foot { margin-top: auto; color: #a08a86; font-size: 19px; }
.foot b { color: #ff5a4a; }
/* leaderboard window, as in game */
.lb { position: absolute; width: 600px; background: #13100b; border: 3px solid #6b5a3a; border-radius: 4px;
  box-shadow: 0 0 0 1px #000, 0 12px 36px rgba(0,0,0,.7); padding: 18px 20px 14px; font-family: 'Liberation Serif', Georgia, serif; }
.lb .ti { font-size: 28px; color: #ffd100; text-align: center; font-weight: bold; text-shadow: 0 1px 2px #000; }
.lb .su { font-size: 15px; color: #9a8f7a; text-align: center; margin-top: 4px; }
.lb .tabs { display: flex; gap: 28px; justify-content: center; margin: 14px 0 10px; font-size: 18px; color: #8a8070; }
.lb .tabs .on { color: #ffd100; border-bottom: 2px solid #ffd100; padding-bottom: 2px; }
.lb table { width: 100%; border-collapse: collapse; font-size: 18px; }
.lb th { color: #9a8f7a; font-weight: normal; font-size: 14px; text-align: right; padding: 3px 6px; border-bottom: 1px solid #3a3020; }
.lb th:nth-child(2) { text-align: left; }
.lb th.s { color: #ffd100; }
.lb td { padding: 4px 6px; text-align: right; text-shadow: 0 1px 1px #000; }
.lb td:nth-child(1) { width: 30px; color: #ffd100; }
.lb td:nth-child(2) { text-align: left; }
.lb tr.hv td { background: rgba(255,209,0,.06); }
.lb .me td { color: #fff; }
.lb .ft { display: flex; justify-content: space-between; font-size: 14px; color: #888; margin-top: 12px; }
.g { color: #55ff55; } .r { color: #ff5555; } .d { color: #aaa; } .wk { color: #bfe6bf; }
.m1 { color: #ffd700 !important; } .m2 { color: #c0c0c0 !important; } .m3 { color: #cd7f32 !important; }
.tt { position: absolute; background: rgba(6,7,20,.94); border: 2px solid #6b7894; border-radius: 6px; padding: 12px 16px;
  font-size: 17px; line-height: 1.4; color: #fff; box-shadow: 0 6px 24px rgba(0,0,0,.7); min-width: 260px; }
.tt .row { display: flex; justify-content: space-between; gap: 24px; }
.counter { position: absolute; display: flex; align-items: center; gap: 10px; font: bold 40px 'Liberation Sans', sans-serif;
  color: #ff3b30; text-shadow: 0 2px 3px #000; }
.counter .sk { width: 40px; height: 40px; border-radius: 50%; background: radial-gradient(circle at 45% 40%, #f2eee6 0%, #b9b2a2 55%, #4a453c 100%); }
.hint { position: absolute; font-size: 18px; color: #ffe9a8; text-shadow: 0 1px 3px #000; }
.key { display: inline-block; border: 1px solid #c9b98a; border-radius: 4px; padding: 0 7px; font-size: 16px; color: #fff; margin: 0 2px; }
`;

const page = (scene, kicker, title, bullets) => `<!DOCTYPE html><html><head><meta charset="utf-8"><style>${CSS}</style></head><body>
<div class="wrap">${scene}<div class="text"><div class="kicker">${kicker}</div><h1>${title}</h1>
<ul>${bullets.map(b => `<li>${b}</li>`).join('')}</ul><div class="foot"><b>HordeSense</b> for WoW Forever</div></div></div></body></html>`;

const CLS = { W: '#c79c6e', P: '#f58cba', H: '#abd473', R: '#fff569', I: '#ffffff', S: '#0070de', M: '#69ccf0', L: '#9482c9', D: '#ff7d0a' };
const rows = [
  ['Brannoc', 'W', '1,284', 402, '3.2', 88, 35],
  ['Sylkie', 'R', '966', 511, '1.9', 40, 31],
  ['Aldren', 'P', '712', 88, '8.1', 12, 26],
  ['Furkan', 'M', '541', 212, '2.6', 31, 23, 'me'],
  ['Wyndra', 'H', '498', 301, '1.7', 9, 22, 'hv'],
  ['Velisande', 'L', '377', 190, '2.0', 0, 19],
  ['Pell', 'I', '205', 150, '1.4', 17, 14],
  ['Moonroot', 'D', '96', 33, '2.9', 5, 9],
];
const table = rows.map((r, i) => {
  const me = r[7] === 'me';
  const rank = me ? `<td style="color:#fff">${i + 1}</td>` : `<td class="${i < 3 ? 'm' + (i + 1) : ''}">${i + 1}</td>`;
  const name = `<td><span style="color:${CLS[r[1]]}">${r[0]}</span>${me ? ' <span style="color:#999">(you)</span>' : ''}</td>`;
  const c = me ? ['', '', '', '', ''] : ['g', 'r', '', 'wk', 'd'];
  return `<tr class="${r[7] || ''}">${rank}${name}<td class="${c[0]}">${r[2]}</td><td class="${c[1]}">${r[3]}</td><td class="${c[2]}">${r[4]}</td><td class="${c[3]}">${r[5]}</td><td class="${c[4]}">${r[6]}</td></tr>`;
}).join('');

const slides = {};
slides['05-leaderboard'] = page(`<div class="scene">
<div class="counter" style="left:70px;top:60px"><span class="sk"></span>3</div>
<div class="hint" style="left:150px;top:72px"><span class="key">Ctrl</span> + left-click the counter</div>
<div class="lb" style="left:42px;top:160px;transform:scale(1.48);transform-origin:top left">
<div class="ti">Leaderboard</div><div class="su">&lt;Iron Vanguard&gt; and friends · 8 HordeSense users</div>
<div class="tabs"><span class="on">Kills</span><span>K/D</span><span>This week</span><span>Graveyard</span></div>
<table><tr><th style="text-align:right">#</th><th>Player</th><th class="s">Kills</th><th>Deaths</th><th>K/D</th><th>Week</th><th>GY</th></tr>${table}</table>
<div class="ft"><span>Click a name to visit their graveyard</span><span>updated 2m ago</span></div></div>
</div>`, 'Leaderboard', 'Who rules your guild?', [
  'Ranks the HordeSense users in your <b>guild</b>, on your <b>friends list</b> and in your <b>group</b>.',
  'Sort by <b>kills</b>, <b>K/D</b>, <b>this week</b> or <b>graveyard level</b>.',
  'Click a name to <b>visit their graveyard</b>.',
  'Open it with <b>Ctrl + left-click</b> on the counter, or <b>/hs lb</b>.',
]);

(async () => {
  const only = process.argv[3];
  const browser = await chromium.launch();
  const pg = await browser.newPage({ viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1.2 });
  for (const [name, html] of Object.entries(slides)) {
    if (only && !name.startsWith(only)) continue;
    await pg.setContent(html);
    await pg.screenshot({ path: `${OUT}/${name}.png` });
    console.log(name);
  }
  await browser.close();
})();
