// Renders MageKit CurseForge gallery images (1920x1080) from HTML mockups.
const { chromium } = require('playwright');
const fs = require('fs');
const OUT = process.argv[2] || 'out';
fs.mkdirSync(OUT, { recursive: true });

const CSS = `
* { box-sizing: border-box; margin: 0; padding: 0; }
body { width: 1600px; height: 900px; overflow: hidden; font-family: 'Liberation Sans', Arial, sans-serif; color: #eee;
  background: radial-gradient(ellipse at 30% 40%, #2a1d4a 0%, #150f28 55%, #0b0816 100%); }
.wrap { position: absolute; inset: 0; display: flex; }
.scene { position: relative; width: 980px; height: 900px; overflow: hidden;
  background: radial-gradient(ellipse at 50% 35%, #5d4a33 0%, #3a2c1d 45%, #1f170f 100%); border-right: 2px solid #b88f42; }
.scene.grass { background: radial-gradient(ellipse at 50% 30%, #4c5d35 0%, #2f3b20 50%, #161c0f 100%); }
.scene.night { background: radial-gradient(ellipse at 50% 45%, #2b3d4f 0%, #18222f 55%, #0b1017 100%); }
.scene.stone { background: radial-gradient(ellipse at 50% 30%, #57524c 0%, #39352f 50%, #1c1a17 100%); }
.scene.ui { background: radial-gradient(ellipse at 50% 40%, #2a2a33 0%, #17171d 60%, #0d0d11 100%); }
.text { flex: 1; padding: 90px 60px 60px 56px; display: flex; flex-direction: column; }
.kicker { color: #b69cff; font-size: 20px; letter-spacing: 3px; text-transform: uppercase; margin-bottom: 18px; }
h1 { font-family: 'Liberation Serif', Georgia, serif; color: #ffd100; font-size: 54px; line-height: 1.08; margin-bottom: 30px;
  text-shadow: 0 2px 0 #000, 0 0 24px rgba(255,209,0,.25); }
ul { list-style: none; }
li { font-size: 24px; line-height: 1.38; color: #ddd; margin-bottom: 20px; padding-left: 30px; position: relative; }
li::before { content: ''; position: absolute; left: 2px; top: 11px; width: 11px; height: 11px; transform: rotate(45deg);
  background: #9b7bff; box-shadow: 0 0 8px #9b7bff; }
li b { color: #fff; }
.foot { margin-top: auto; display: flex; align-items: center; gap: 14px; color: #8e86a8; font-size: 19px; }
.foot .logo { width: 38px; height: 38px; }
.y { color: #ffd100; } .g { color: #4fe35f; } .r { color: #ff5555; } .gr { color: #9a9a9a; } .w { color: #fff; }
.ar { color: #ff7a66; } .p { color: #b69cff; }

/* icons */
.ic { position: relative; display: inline-block; border: 2px solid #b88f42; border-radius: 3px; flex: none; overflow: hidden; }
.ic::after { content: ''; position: absolute; inset: 0; background: linear-gradient(160deg, rgba(255,255,255,.45) 0%, rgba(255,255,255,0) 45%); }
.ic .n { position: absolute; right: 2px; bottom: 0; font-size: 13px; font-weight: bold; color: #fff; text-shadow: 1px 1px 0 #000, -1px -1px 0 #000; z-index: 2; }
.ai { background: radial-gradient(circle at 40% 35%, #e3d4ff 0%, #8b5cf6 35%, #3b1d7a 75%, #160a33 100%); }
.ab { background: radial-gradient(circle at 50% 40%, #fff3c4 0%, #d58bff 30%, #6a1fb5 70%, #24083f 100%); }
.ma { background: radial-gradient(circle at 45% 35%, #f3e8ff 0%, #c084fc 30%, #5b21b6 70%, #1e0a40 100%); }
.ice { background: radial-gradient(circle at 45% 35%, #f0fbff 0%, #7dd3fc 35%, #1e6aa8 75%, #0a2740 100%); }
.amp { background: radial-gradient(circle at 50% 45%, #ffe9fb 0%, #f472b6 35%, #831843 80%, #2a0716 100%); }
.ruby { background: radial-gradient(circle at 40% 35%, #ffd6c8 0%, #ef4444 40%, #7f1d1d 85%); }
.citrine { background: radial-gradient(circle at 40% 35%, #fff7c2 0%, #eab308 40%, #713f12 85%); }
.jade { background: radial-gradient(circle at 40% 35%, #d1fae5 0%, #10b981 40%, #064e3b 85%); }
.water { background: radial-gradient(circle at 45% 35%, #f0f9ff 0%, #60a5fa 40%, #1e3a8a 85%); }
.food { background: radial-gradient(circle at 45% 35%, #fde8c8 0%, #c98b4a 40%, #5a3412 85%); }
.fed { background: radial-gradient(circle at 45% 40%, #ffe3b3 0%, #f97316 40%, #6b2307 85%); }
.bag { background: radial-gradient(circle at 45% 40%, #e2f7c9 0%, #65a30d 40%, #2a3d08 85%); }
.tent { background: radial-gradient(circle at 45% 40%, #f5e6c8 0%, #b08850 40%, #4a3517 85%); }
.hs { background: radial-gradient(circle at 45% 35%, #e5edf5 0%, #7c93ad 40%, #2b3a4d 85%); }
.hp { background: radial-gradient(circle at 45% 35%, #ffd5d5 0%, #dc2626 40%, #450a0a 85%); }
.mp { background: radial-gradient(circle at 45% 35%, #dbeafe 0%, #2563eb 40%, #0b1e57 85%); }
.port { background: radial-gradient(circle at 50% 50%, #fff 0%, #a78bfa 25%, #4c1d95 60%, #12062b 100%); }
.powder { background: radial-gradient(circle at 45% 40%, #ffe4f2 0%, #e879f9 40%, #581c87 85%); }
.rune { background: radial-gradient(circle at 45% 40%, #e0e7ff 0%, #818cf8 40%, #1e1b4b 85%); }
.decurse { background: radial-gradient(circle at 45% 40%, #eaffd9 0%, #7ed957 35%, #2f6b1c 70%, #0f2408 100%); }
.cursed { background: radial-gradient(circle at 50% 45%, #f5d0ff 0%, #a21caf 40%, #3b0742 85%); }
.healthstone { background: radial-gradient(circle at 45% 40%, #dcfce7 0%, #22c55e 40%, #14532d 85%); }

/* Quick Buff box */
.qbw { position: absolute; }
.qb { position: relative; width: 300px; height: 54px; border-radius: 12px;
  background: linear-gradient(180deg, rgba(52,46,66,.80) 0%, rgba(20,18,28,.82) 100%);
  box-shadow: inset 0 1px 0 rgba(255,255,255,.14), 0 6px 18px rgba(0,0,0,.55);
  display: flex; align-items: center; padding: 6px; gap: 11px; }
.qb:has(+ .queue), .qb:has(+ .strip) { border-radius: 12px 12px 0 0; }
.qb .ic { width: 42px; height: 42px; border: none; border-radius: 7px; }
.qb .who { font-size: 19px; color: #f3f0f8; white-space: nowrap; }
.qb .more { font-size: 15px; color: #b6b0c4; margin-top: 3px; white-space: nowrap; }
.qb .y { color: #f2d27a; } .qb .gr { color: #9c96aa; } .qb .r { color: #e8968a; }
.qb.set { background: linear-gradient(180deg, rgba(40,72,52,.80) 0%, rgba(18,34,24,.82) 100%); justify-content: center;
  box-shadow: inset 0 1px 0 rgba(255,255,255,.14), 0 0 18px rgba(90,210,120,.38); }
.qb.set .big { font-size: 24px; color: #a6e8b0; font-weight: bold; text-shadow: 0 1px 2px rgba(0,0,0,.8); }
.qb.combat { background: linear-gradient(180deg, rgba(72,40,44,.80) 0%, rgba(32,18,22,.82) 100%);
  box-shadow: inset 0 1px 0 rgba(255,255,255,.12), 0 6px 18px rgba(0,0,0,.55); }
.queue { width: 300px; height: 34px; display: flex; align-items: center; gap: 4px; padding: 0 8px 0 6px;
  background: rgba(20,18,28,.82); border-top: 1px solid rgba(255,255,255,.08); border-radius: 0 0 12px 12px;
  box-shadow: 0 6px 18px rgba(0,0,0,.55); font-size: 14px; color: #aaa3b8; }
.queue .ic { width: 24px; height: 24px; border: none; border-radius: 5px; }
.queue .ic .n { font-size: 11px; }
.strip { width: 300px; height: 54px; display: flex; background: transparent; border: 2px solid rgba(118,112,133,.75); border-radius: 12px; }
.strip .s { flex: 1; display: flex; align-items: center; justify-content: center; gap: 7px; font-size: 17px; font-weight: bold; color: #eee; }
.strip .s + .s { border-left: 1px solid rgba(255,255,255,.07); }
.strip .r { color: #f0a094; }
.strip .ic { width: 28px; height: 28px; border: none; border-radius: 6px; }

/* party frames */
.pf { width: 300px; height: 62px; display: flex; align-items: center; gap: 8px; margin-bottom: 10px; }
.pf .pt { width: 54px; height: 54px; border-radius: 50%; border: 3px solid #c9a24c; flex: none; box-shadow: 0 0 0 2px #000; }
.pf .bars { flex: 1; background: rgba(0,0,0,.7); border: 1px solid #555; padding: 3px; border-radius: 2px; }
.pf .nm { font-size: 15px; font-weight: bold; margin: 0 0 3px 2px; text-shadow: 1px 1px 0 #000; }
.pf .hpb { height: 14px; background: linear-gradient(#36d13f, #138a1b); }
.pf .mpb { height: 8px; margin-top: 2px; background: linear-gradient(#3d7bff, #1336a8); }
.pf .rb { height: 8px; margin-top: 2px; background: linear-gradient(#ffb43d, #a86413); }
.pf .eb { height: 8px; margin-top: 2px; background: linear-gradient(#ffe96b, #b09a13); }
.pf .bf { display: flex; gap: 2px; margin-top: 3px; height: 14px; }
.pf .bf .ic { width: 14px; height: 14px; border-width: 1px; }

/* tooltip */
.tt { position: absolute; background: rgba(6,7,20,.94); border: 2px solid #6b7894; border-radius: 6px; padding: 12px 16px; font-size: 17px; line-height: 1.38;
  color: #fff; box-shadow: 0 6px 24px rgba(0,0,0,.7); min-width: 300px; }
.tt .t { font-size: 19px; color: #fff; }
.tt .sp { height: 10px; }
.tt .ic { width: 16px; height: 16px; border-width: 1px; vertical-align: -3px; margin-right: 4px; }

.cap { position: absolute; font-size: 17px; color: #ffe9a8; background: rgba(0,0,0,.55); border: 1px solid rgba(255,209,0,.45);
  padding: 6px 12px; border-radius: 16px; }
.cap::before { content: ''; display: inline-block; width: 8px; height: 8px; border-radius: 50%; background: #ffd100; margin-right: 8px; vertical-align: 1px; }
.label { position: absolute; font-size: 18px; letter-spacing: 2px; text-transform: uppercase; color: #cfc6b0; }

/* options window */
.win { position: absolute; background: #121216; border: 2px solid #6d6d75; border-radius: 6px; box-shadow: 0 8px 30px rgba(0,0,0,.7); padding: 22px 24px; }
.win h2 { font-size: 30px; color: #ffd100; font-weight: normal; margin-bottom: 4px; }
.win .sub { font-size: 15px; color: #ddd; margin-bottom: 16px; }
.win table { border-collapse: collapse; font-size: 16px; }
.win th { color: #ffd100; font-weight: normal; padding: 4px 10px; text-align: center; }
.win td { padding: 4px 10px; text-align: center; }
.win td:first-child { text-align: left; color: #fff; white-space: nowrap; }
.cb { display: inline-block; width: 20px; height: 20px; border: 2px solid #8a8a8a; border-radius: 3px; background: #1d1d22; position: relative; vertical-align: middle; }
.cb.on::after { content: '✔'; position: absolute; left: 1px; top: -5px; font-size: 20px; color: #ffd100; text-shadow: 0 0 3px #000; }
.win .hdr { color: #ffd100; font-size: 18px; margin: 14px 0 8px; }
.ord { display: flex; align-items: center; gap: 10px; height: 38px; padding: 0 10px; margin-bottom: 5px; background: #1d1d24; border: 1px solid #3a3a44; border-radius: 3px; font-size: 16px; }
.ord .num { width: 22px; color: #9a9a9a; text-align: right; }
.ord .ic { width: 26px; height: 26px; border-width: 1px; }
.ord .arr { margin-left: auto; color: #c8c8c8; font-size: 14px; letter-spacing: 6px; }
.ord.drag { background: #2d2640; border-color: #9b7bff; transform: translateX(14px) rotate(-1deg); box-shadow: 0 6px 18px rgba(0,0,0,.6); }
.ord.gap { background: transparent; border: 1px dashed #9b7bff; }
.ord .grip { color: #6d6d75; letter-spacing: -2px; }
.slider { white-space: nowrap; display: flex; align-items: center; gap: 10px; font-size: 15px; margin: 6px 0; }
.slider .bar { width: 150px; height: 8px; background: #333; border: 1px solid #666; border-radius: 4px; position: relative; }
.slider .bar i { position: absolute; top: -5px; width: 10px; height: 16px; background: #ccc; border-radius: 2px; }

/* action bar */
.abar { position: absolute; display: flex; gap: 6px; padding: 8px; background: rgba(0,0,0,.6); border: 2px solid #6d5a3a; border-radius: 6px; }
.abar .slot { width: 64px; height: 64px; position: relative; }
.abar .slot .ic { width: 64px; height: 64px; border-color: #777; }
.abar .slot .ic .n { font-size: 17px; top: 2px; bottom: auto; right: 4px; }
.abar .slot.empty { background: rgba(255,255,255,.05); border: 2px solid #444; border-radius: 3px; }
.abar .slot .k { position: absolute; left: 4px; top: 2px; font-size: 13px; color: #ddd; text-shadow: 1px 1px 0 #000; z-index: 3; }
.abar .slot .mn { position: absolute; left: 0; right: 0; bottom: 2px; text-align: center; font-size: 11px; color: #fff; text-shadow: 1px 1px 0 #000; z-index: 3; }
.abar.big .slot, .abar.big .slot .ic { width: 96px; height: 96px; } .abar.big .slot .mn { font-size: 14px; } .abar.big .slot .ic .n { font-size: 22px; }
.rw { position: absolute; left: 0; right: 0; text-align: center; font-size: 32px; font-weight: bold; color: #ff4848; text-shadow: 2px 2px 0 #000, 0 0 12px rgba(0,0,0,.8); }
.chat { position: absolute; font-size: 17px; line-height: 1.45; text-shadow: 1px 1px 0 #000; background: rgba(0,0,0,.35); padding: 10px 14px; border-radius: 4px; }
`;

const LOGO = `<svg class="logo" viewBox="0 0 40 40"><defs><radialGradient id="lg" cx="40%" cy="35%"><stop offset="0" stop-color="#efe4ff"/><stop offset=".45" stop-color="#8b5cf6"/><stop offset="1" stop-color="#1e0a40"/></radialGradient></defs><rect x="1" y="1" width="38" height="38" rx="4" fill="url(#lg)" stroke="#b88f42" stroke-width="2"/><path d="M20 7 L24 17 L34 20 L24 23 L20 33 L16 23 L6 20 L16 17 Z" fill="#fff" opacity=".85"/></svg>`;

const ic = (cls, n = '', size) => `<span class="ic ${cls}"${size ? ` style="width:${size}px;height:${size}px"` : ''}>${n !== '' ? `<span class="n">${n}</span>` : ''}</span>`;

const page = (scene, kicker, title, bullets) => `<!DOCTYPE html><html><head><style>${CSS}</style></head><body><div class="wrap">
${scene}
<div class="text"><div class="kicker">${kicker}</div><h1>${title}</h1><ul>${bullets.map(b => `<li>${b}</li>`).join('')}</ul>
<div class="foot">${LOGO}<span>MageKit &middot; for WoW Forever</span></div></div></div></body></html>`;

const qb = (icon, who, more, extra = '') => `<div class="qb">${ic(icon)}<div><div class="who">${who}</div><div class="more">${more}</div></div></div>${extra}`;
const queue = (items, more) => `<div class="queue">${items.map(([c, n]) => ic(c, n || '')).join('')}${more ? `<span>&nbsp;+${more} more</span>` : ''}</div>`;
const allset = (gem = 1, water = 40, food = 20, lowWater = false) => `<div class="strip"><div class="s">${ic('ruby')}<span>${gem}</span></div><div class="s">${ic('water')}<span class="${lowWater ? 'r' : ''}">${water}</span></div><div class="s">${ic('food')}<span>${food}</span></div></div>`;

const CLASS = { mage: '#69ccf0', warrior: '#c79c6e', priest: '#ffffff', rogue: '#fff569', hunter: '#abd473', druid: '#ff7d0a', paladin: '#f58cba', warlock: '#9482c9' };
const pf = (name, cls, pw, buffs = [], hp = 100) => `<div class="pf"><div class="pt" style="background: radial-gradient(circle at 40% 35%, #fff 0%, ${CLASS[cls]} 30%, #222 95%)"></div>
<div class="bars"><div class="nm" style="color:${CLASS[cls]}">${name}</div><div class="hpb" style="width:${hp}%"></div><div class="${pw}"></div>
<div class="bf">${buffs.map(b => ic(b)).join('')}</div></div></div>`;

// ---------------------------------------------------------------- wheel (SVG)
function wheel(size = 640, hover = 'Undercity') {
  const c = size / 2, R1 = size * 0.17, R2 = size * 0.29, Rr = size * 0.355;
  const cities = [['Orgrimmar', '#c0392b'], ['Undercity', '#6c2d91'], ['Thunder Bluff', '#b8770b'], ['Stormwind', '#2e86c1'], ['Ironforge', '#7f8c8d'], ['Darnassus', '#16a085']];
  let s = `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}"><defs>
  <filter id="gl"><feGaussianBlur stdDeviation="4" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
  <radialGradient id="ctr"><stop offset="0" stop-color="#fff"/><stop offset=".4" stop-color="#7c93ad"/><stop offset="1" stop-color="#2b3a4d"/></radialGradient></defs>`;
  // hover slice
  const hi = cities.findIndex(x => x[0] === hover);
  const a0 = (-90 + hi * 60 - 30) * Math.PI / 180, a1 = (-90 + hi * 60 + 30) * Math.PI / 180;
  if (hi >= 0) s += `<path d="M${c} ${c} L${c + Rr * Math.cos(a0)} ${c + Rr * Math.sin(a0)} A${Rr} ${Rr} 0 0 1 ${c + Rr * Math.cos(a1)} ${c + Rr * Math.sin(a1)} Z" fill="rgba(167,139,250,.28)"/>`;
  for (let i = 0; i < 6; i++) { const a = (-90 + i * 60 + 30) * Math.PI / 180; s += `<line x1="${c + size * .11 * Math.cos(a)}" y1="${c + size * .11 * Math.sin(a)}" x2="${c + Rr * Math.cos(a)}" y2="${c + Rr * Math.sin(a)}" stroke="rgba(200,190,255,.35)" stroke-width="1.5"/>`; }
  for (const [r, w] of [[Rr, 3], [R2 + size * .055, 0], [R1 + size * .055, 0]]) if (w) s += `<circle cx="${c}" cy="${c}" r="${r}" fill="none" stroke="#c4b5fd" stroke-width="${w}" filter="url(#gl)"/>`;
  s += `<circle cx="${c}" cy="${c}" r="${(R1 + R2) / 2}" fill="none" stroke="#c4b5fd" stroke-width="2.5" filter="url(#gl)"/>`;
  s += `<circle cx="${c}" cy="${c}" r="${Rr + 14}" fill="none" stroke="#8b7cf6" stroke-width="2" stroke-dasharray="3 9"/>`;
  for (let t = 0; t < 72; t++) { const a = t * 5 * Math.PI / 180, l = t % 6 === 0 ? 14 : 6; s += `<line x1="${c + Rr * Math.cos(a)}" y1="${c + Rr * Math.sin(a)}" x2="${c + (Rr - l) * Math.cos(a)}" y2="${c + (Rr - l) * Math.sin(a)}" stroke="#c4b5fd" stroke-width="1.5"/>`; }
  const orb = (x, y, r, col, letter, dim) => `<g opacity="${dim ? .35 : 1}"><circle cx="${x}" cy="${y}" r="${r}" fill="${col}" stroke="#d4a84a" stroke-width="4"/><circle cx="${x - r * .3}" cy="${y - r * .35}" r="${r * .35}" fill="rgba(255,255,255,.25)"/><text x="${x}" y="${y + r * .32}" text-anchor="middle" font-size="${r * .9}" font-weight="bold" fill="#fff" stroke="#000" stroke-width="1.2" font-family="Liberation Sans">${letter}</text></g>`;
  cities.forEach(([name, col], i) => {
    const a = (-90 + i * 60) * Math.PI / 180;
    s += orb(c + R1 * Math.cos(a), c + R1 * Math.sin(a), size * .052, col, 'T', name === 'Darnassus');
    s += orb(c + R2 * Math.cos(a), c + R2 * Math.sin(a), size * .052, col, 'P', name === 'Darnassus' || name === 'Ironforge');
    const lx = c + (Rr + 38) * Math.cos(a), ly = c + (Rr + 38) * Math.sin(a) + 7;
    s += `<text x="${lx}" y="${ly}" text-anchor="middle" font-size="${size * .03}" fill="${name === hover ? '#fff' : '#ffd100'}" stroke="#000" stroke-width="3" paint-order="stroke" font-family="Liberation Sans" font-weight="bold">${name}</text>`;
  });
  s += `<circle cx="${c}" cy="${c}" r="${size * .11}" fill="rgba(20,16,40,.75)" stroke="#a78bfa" stroke-width="2"/>`;
  s += `<circle cx="${c}" cy="${c - size * .025}" r="${size * .045}" fill="url(#ctr)" stroke="#d4a84a" stroke-width="3"/>`;
  s += `<text x="${c}" y="${c + size * .055}" text-anchor="middle" font-size="${size * .024}" fill="#fff" font-family="Liberation Sans" stroke="#000" stroke-width="2.5" paint-order="stroke">${hover ? 'Portal: ' + hover : 'Orgrimmar'}</text>`;
  s += `<text x="${c}" y="${c + size * .085}" text-anchor="middle" font-size="${size * .021}" fill="#b69cff" font-family="Liberation Sans" stroke="#000" stroke-width="2.5" paint-order="stroke">${hover ? 'Rune of Portals: 6' : ''}</text>`;
  return s + '</svg>';
}

// ---------------------------------------------------------------- slides
const party = (bf) => pf('Aldrin', 'mage', 'mpb', bf[0]) + pf('Brakka', 'warrior', 'rb', bf[1], 92) + pf('Lunessa', 'priest', 'mpb', bf[2]) + pf('Vex', 'rogue', 'eb', bf[3], 80) + pf('Torvald', 'hunter', 'mpb', bf[4]);

const slides = {};

slides['01-overview'] = page(`<div class="scene">
<div class="label" style="left:60px;top:60px">Quick Buff</div>
<div class="qbw" style="left:60px;top:100px">${qb('ai', '<span style="color:#fff">Lunessa</span>', 'Arcane Intellect')}${queue([['ai', 2], ['ma'], ['ruby']], 1)}</div>
<div class="qbw" style="left:60px;top:250px">${allset(2, 40, 20)}</div>
<div class="label" style="left:60px;top:400px">Macros</div>
<div class="abar" style="left:60px;top:440px">
 <div class="slot">${ic('port', '', 64)}<span class="mn">MK Portals</span></div>
 <div class="slot">${ic('healthstone', '3', 64)}<span class="mn">MK Health</span></div>
 <div class="slot">${ic('ruby', '1', 64)}<span class="mn">MK Mana</span></div></div>
<div class="label" style="left:60px;top:580px">XP bonus</div>
<div class="qbw" style="left:60px;top:620px">${qb('fed', '<span class="y">Roasted Boar Meat</span>', 'XP bonus: +5% kill XP')}</div>
<div style="position:absolute;left:420px;top:150px">${wheel(540, 'Undercity')}</div>
<div class="label" style="left:600px;top:110px">Portal ring</div>
</div>`, 'MageKit for WoW Forever', 'One button for every mage chore', [
  '<b>Quick Buff</b>: one click (or keybind) casts your next missing buff on the right person.',
  '<b>Conjures</b> mana gems, water and food when you run low, then shows just your counts in a grey outline.',
  '<b>XP bonus</b> reminders while leveling: Well Fed, sleeping bag, camp tent.',
  '<b>Portal ring</b> with every teleport and portal, plus smart <b>MK Health / MK Mana</b> macros.',
]);

slides['02-quick-buff'] = page(`<div class="scene grass">
<div style="position:absolute;left:60px;top:70px">${party([['ma', 'ai'], ['ai'], [], ['ai'], []])}
<div style="margin-top:6px">${qb('ai', '<span style="color:#fff">Lunessa</span>', 'Arcane Intellect')}${queue([['ai', 2], ['amp']], 1)}</div></div>
<div class="tt" style="left:400px;top:330px">
<div class="t">MageKit Quick Buff</div><div class="w">Click: Arcane Intellect on Lunessa</div><div class="sp"></div>
<div class="y">Arcane Intellect missing (3):</div><div>&nbsp;&nbsp;Lunessa</div><div>&nbsp;&nbsp;Torvald</div><div>&nbsp;&nbsp;Brakka <span class="r">out of range</span></div><div class="sp"></div>
<div class="y">Amplify Magic missing (5):</div><div>&nbsp;&nbsp;Aldrin, Brakka, Lunessa, Vex, Torvald</div><div class="sp"></div>
<div class="gr">Right-click: options</div><div class="gr">Shift+drag: move.</div></div>
<div class="cap" style="left:400px;top:520px;display:none"></div>
<div class="cap" style="left:400px;top:120px">Sits right under your party frames</div>
<div class="cap" style="left:400px;top:190px">Shows who gets what next</div>
</div>`, 'Quick Buff', 'Spam one key, everyone gets buffed', [
  'Shows the spell and the target, always <b>as wide as your party frame</b>. The small box under it lists what comes next.',
  'Covers <b>Arcane Intellect</b>, your <b>armor</b> and optional <b>Amplify / Dampen Magic</b>, plus your target outside the group.',
  'Hover to see <b>who is missing what</b> and who is out of range.',
  'Low-level friends get the <b>highest rank they can take</b>. Buffs under 5 minutes count as missing.',
]);

const raidGroup = (n, names, missing) => `<div style="width:200px"><div class="y" style="font-size:16px;margin-bottom:4px">Group ${n}</div>
${names.map((nm, i) => `<div style="height:34px;margin-bottom:3px;background:rgba(0,0,0,.6);border:1px solid #555;position:relative;padding:2px 6px">
<div style="position:absolute;left:0;top:0;bottom:0;width:${[100, 88, 100, 74, 100][i]}%;background:linear-gradient(${nm[1]}aa,${nm[1]}55)"></div>
<span style="position:relative;font-size:14px;font-weight:bold;text-shadow:1px 1px 0 #000">${nm[0]}</span>
${missing.includes(i) ? '' : `<span style="position:absolute;right:4px;top:8px">${ic('ab', '', 16)}</span>`}</div>`).join('')}</div>`;
slides['03-raid-brilliance'] = page(`<div class="scene stone">
<div style="position:absolute;left:60px;top:70px;display:grid;grid-template-columns:repeat(4,200px);gap:16px">
${raidGroup(1, [['Aldrin', CLASS.mage], ['Brakka', CLASS.warrior], ['Lunessa', CLASS.priest], ['Vex', CLASS.rogue], ['Torvald', CLASS.hunter]], [])}
${raidGroup(2, [['Grenna', CLASS.warrior], ['Oslo', CLASS.paladin], ['Mirel', CLASS.druid], ['Kazh', CLASS.warlock], ['Pell', CLASS.priest]], [4])}
${raidGroup(3, [['Draska', CLASS.warlock], ['Yorrin', CLASS.hunter], ['Feyla', CLASS.druid], ['Bront', CLASS.paladin], ['Ishka', CLASS.priest]], [0, 1, 2, 4])}
${raidGroup(4, [['Holt', CLASS.warrior], ['Neri', CLASS.mage], ['Quill', CLASS.rogue], ['Saba', CLASS.priest], ['Tamsin', CLASS.paladin]], [1, 3])}
</div>
<div class="qbw" style="left:60px;top:330px">${qb('ab', '<span class="y">Arcane Brilliance</span> <span class="gr">(group 3)</span>', 'Whole party')}${queue([['ab', 2], ['ab', 1]], 0)}</div>
<div class="tt" style="left:400px;top:330px"><div class="t">MageKit Quick Buff</div>
<div class="w">Click: Arcane Brilliance on the group of Draska (4 need it)</div><div class="sp"></div>
<div class="y">Arcane Brilliance missing (7):</div><div>&nbsp;&nbsp;Draska, Yorrin, Feyla, Ishka</div><div>&nbsp;&nbsp;Neri, Saba</div><div>&nbsp;&nbsp;Pell <span class="r">out of range</span></div></div>
<div class="cap" style="left:60px;top:680px">Group 3 has the most people missing it, so it goes first</div>
</div>`, 'Parties and raids', 'Arcane Brilliance where it counts', [
  'Uses <b>Arcane Brilliance</b> when enough of your party needs it and you carry Arcane Powder (you pick how many).',
  'In a raid it goes <b>group by group</b>: the group with the most people missing it is next.',
  'Never wastes a single Arcane Intellect where you only want Brilliance.',
]);

slides['04-conjure-all-set'] = page(`<div class="scene">
<div class="label" style="left:60px;top:70px">Running low</div>
<div class="qbw" style="left:60px;top:110px">${qb('ruby', '<span class="y">Conjure Mana Ruby</span>', 'No mana gem')}${queue([['water'], ['food']], 0)}</div>
<div class="qbw" style="left:60px;top:240px">${qb('water', '<span class="y">Conjure Water</span>', '12 left (keep 20)')}</div>
<div class="label" style="left:60px;top:370px">Done</div>
<div class="qbw" style="left:60px;top:410px">${allset(1, 40, 20)}</div>
<div class="cap" style="left:60px;top:530px">Click Water or Food to conjure more of it</div>
<div class="label" style="left:60px;top:610px">In combat</div>
<div class="qbw" style="left:60px;top:650px"><div class="qb combat" style="justify-content:center"><span style="font-size:22px;font-weight:bold;color:#f0a89c;position:relative;z-index:2">In combat</span></div></div>
<div class="tt" style="left:450px;top:110px"><div class="t">MageKit Quick Buff</div><div class="g">Everyone has their buffs.</div><div class="sp"></div>
<div class="y">Supplies (have / keep):</div>
<div>&nbsp;&nbsp;${ic('ruby')}Mana Ruby: 1</div><div>&nbsp;&nbsp;${ic('citrine')}Mana Citrine: 1</div>
<div>&nbsp;&nbsp;${ic('water')}Water: 40 / 20</div><div>&nbsp;&nbsp;${ic('food')}Food: 20 / 20</div>
<div>&nbsp;&nbsp;${ic('powder')}Arcane Powder: <span class="r">3</span> / 20</div><div>&nbsp;&nbsp;${ic('rune')}Rune of Teleportation: 8 / 5</div><div>&nbsp;&nbsp;${ic('rune')}Rune of Portals: 6 / 5</div>
<div class="sp"></div><div class="gr">Right-click: options</div></div>
</div>`, 'Conjure and supplies', 'Never run dry again', [
  'Once everyone is buffed, it <b>conjures what you are low on</b>: mana gem, then water, then food.',
  'When all is done you see just your <b>gem, water and food counts</b> in a grey outline. Click water or food to make more.',
  'Hover for every <b>reagent</b> you carry against the amount you want to keep.',
  'In combat it says so and waits, then picks up right after the fight.',
]);

slides['05-xp-bonus'] = page(`<div class="scene grass">
<div class="label" style="left:60px;top:70px">While leveling</div>
<div class="qbw" style="left:60px;top:110px">${qb('fed', '<span class="y">Roasted Boar Meat</span>', 'XP bonus: +5% kill XP')}${queue([['bag'], ['tent']], 0)}</div>
<div class="qbw" style="left:60px;top:250px">${qb('bag', '<span class="y">Cozy Sleeping Bag</span>', 'XP bonus: XP buff')}</div>
<div class="qbw" style="left:60px;top:350px">${qb('tent', '<span class="y">Camp Tent</span>', 'XP bonus: rested XP')}</div>
<div class="tt" style="left:430px;top:110px"><div class="t">MageKit Quick Buff</div><div class="w">Click: Roasted Boar Meat</div>
<div class="g">Everyone has their buffs.</div><div class="sp"></div>
<div class="y">XP bonus:</div><div>&nbsp;&nbsp;Well Fed (cooked food): <span class="r">missing</span></div>
<div>&nbsp;&nbsp;Cozy Sleeping Bag: <span class="r">missing</span></div><div>&nbsp;&nbsp;Camp Tent: <span class="gr">missing (no campfire)</span></div>
<div class="sp"></div><div class="gr">Right-click: options</div></div>
<div style="position:absolute;left:470px;top:470px;width:420px;height:300px">
  <div style="position:absolute;left:30px;top:20px;width:0;height:0;border-left:110px solid transparent;border-right:110px solid transparent;border-bottom:150px solid #8a6a3e;filter:drop-shadow(0 6px 8px #000)"></div>
 <div style="position:absolute;left:115px;top:95px;width:0;height:0;border-left:25px solid transparent;border-right:25px solid transparent;border-bottom:75px solid #3a2a16"></div>
 <div style="position:absolute;left:250px;top:110px;width:150px;height:150px;border-radius:50%;background:radial-gradient(circle,#fff2b0 0%,#ffa01f 22%,rgba(255,90,0,.35) 50%,rgba(255,80,0,0) 72%)"></div>
</div>
<div class="cap" style="left:470px;top:800px">At a campfire it places your tent for rested XP</div>
</div>`, 'XP bonus', 'Level faster without thinking', [
  'Below max level, Quick Buff keeps your <b>XP buffs</b> up after buffs and supplies.',
  '<b>Well Fed (cooked food)</b>: eats your best cooked food (+5% kill XP). Conjured food never counts.',
  '<b>Cozy Sleeping Bag</b> when it is off cooldown, and your <b>Camp Tent</b> at a campfire.',
  'Choose where each one is on: Solo, Group, Dungeon or Raid.',
]);

slides['06-portal-ring'] = page(`<div class="scene night">
<div style="position:absolute;left:150px;top:70px">${wheel(690, 'Undercity')}</div>
<div class="abar" style="left:360px;top:790px">
 <div class="slot">${ic('port', '', 64)}<span class="k">1</span><span class="mn">MK Portals</span></div>
 <div class="slot empty"></div><div class="slot empty"></div><div class="slot empty"></div></div>
</div>`, 'Portal ring', 'Every teleport and portal in one wheel', [
  'Click the <b>MK Portals</b> macro and a ring opens in the middle of your screen.',
  '<b>Teleports inside, portals outside</b>, city names around the edge.',
  'Hover a spell for its name and your <b>rune count</b>. No rune? It is greyed out.',
  'Your <b>Hearthstone</b> sits in the center, with where it goes and its cooldown.',
]);

const cbs = (on) => on.map(o => `<span class="c">${o === null ? '' : `<span class="cb ${o ? 'on' : ''}"></span>`}</span>`).join('');
const qrow = (name, icon, on, set = '') => `<div class="qr"><span class="nm">${ic(icon)}${name}</span>${on ? cbs(on) : '<span class="every">everywhere</span>'}<span class="set">${set}</span></div>`;
const step = (n, rows, cls = '') => `<div class="step ${cls}"><span class="grip"><i></i><i></i><i></i><i></i><i></i><i></i></span><span class="no">${n}.</span><div class="rows">${rows}</div><span class="arr">▲<br>▼</span></div>`;
const stepper = (t) => `<span class="stp">◀ <span class="y">${t}</span> ▶</span>`;
slides['07-options'] = page(`<div class="scene ui">
<style>
.win.qbt { width: 900px; padding: 20px 22px; }
.qbt .head { display: flex; font-size: 16px; color: #ffd100; margin: 0 0 6px 0; }
.qbt .head .now { width: 320px; padding-left: 44px; color: #ddd; font-size: 14px; }
.qbt .head .c { width: 78px; text-align: center; }
.step { position: relative; display: flex; align-items: center; background: #1b1b21; border: 1px solid #3a3a44; border-radius: 3px; padding: 3px 6px; margin-bottom: 5px; }
.step .grip { width: 14px; display: grid; grid-template-columns: 4px 4px; gap: 4px 4px; align-self: center; margin-left: 2px; }
.step .grip i { width: 4px; height: 4px; background: #999; border-radius: 1px; }
.step.drag .grip i { background: #fff; }
.step.drag { outline: 3px solid rgba(155,123,255,.45); outline-offset: 2px; }
.step .no { width: 30px; align-self: flex-start; margin-top: 6px; color: #ffd100; font-size: 18px; text-align: right; padding-right: 8px; }
.step .rows { flex: 1; }
.step .arr { width: 40px; text-align: center; color: #c8c8c8; font-size: 13px; line-height: 1.3; }
.step.drag { background: #4a3378; border-color: #d9c8ff; transform: translateX(16px) rotate(-.6deg); box-shadow: 0 8px 22px rgba(0,0,0,.7); z-index: 2; }
.step.gap { height: 12px; background: transparent; border: 1px dashed #9b7bff; }
.qr { display: flex; align-items: center; height: 31px; font-size: 16px; }
.qr .nm { width: 280px; display: flex; align-items: center; gap: 8px; color: #fff; white-space: nowrap; }
.qr .nm .ic { width: 24px; height: 24px; border-width: 1px; }
.qr .c { width: 78px; text-align: center; }
.qr .every { width: 312px; color: #777; font-size: 14px; padding-left: 26px; }
.qr .set { flex: 1; font-size: 15px; white-space: nowrap; }
.stp { color: #c8c8c8; }
</style>
<div class="win qbt" style="left:40px;top:40px">
<h2>MageKit Quick Buff</h2><div class="sub">Top goes first. Drag a step by its dots to move it. Tick where it runs.</div>
<div class="head"><span class="now">Now: <span class="y">Group</span></span><span class="c">Solo</span><span class="c">Group</span><span class="c">Dungeon</span><span class="c">Raid</span></div>
${step(1, qrow('Arcane Intellect', 'ai', [1, 1, 1, 0]) + qrow('Arcane Brilliance', 'ab', [0, 1, 1, 1], stepper('at 3 missing')))}
${step(2, qrow('Mage Armor', 'ma', [0, 1, 1, 1]) + qrow('Ice Armor', 'ice', [1, 0, 0, 0]) + qrow('Frost Armor', 'ice', [0, 0, 0, 0]))}
${step(3, qrow('Conjure water', 'water', null, stepper('keep 20')), 'drag')}
${step(4, qrow('Mana Ruby', 'ruby', [1, 1, 1, 1]) + qrow('Mana Citrine', 'citrine', [0, 1, 1, 1]) + qrow('Mana Jade', 'jade', [0, 0, 1, 1]))}
${step(5, qrow('Amplify Magic', 'amp', [0, 0, 1, 0]) + qrow('Dampen Magic', 'amp', [0, 0, 0, 0]))}
${step(6, qrow('Conjure food', 'food', null, stepper('keep 20')))}
${step(7, qrow('Well Fed food', 'fed', [1, 1, 1, 0]))}
${step(8, qrow('Cozy Sleeping Bag', 'bag', [1, 1, 0, 0]))}
</div>
</div>`, 'Options', 'Every step in one table', [
  'Each box is a <b>Quick Buff step</b>, top to bottom in the order it runs.',
  '<b>Drag a step</b> by its dots, or use its arrows, to choose what comes first.',
  'Tick <b>Solo, Group, Dungeon or Raid</b> per buff, gem and XP bonus. Ice Armor solo, Mage Armor in dungeons? Done.',
  'Thresholds sit in the same row: <b>Brilliance at 3 missing</b>, keep 20 water.',
]);

slides['08-macros-city'] = page(`<div class="scene stone">
<div class="rw" style="top:150px">Buy reagents: Arcane Powder 3/20, Rune of Portals 0/5</div>
<div style="position:absolute;left:0;right:0;top:240px;text-align:center;font-family:'Liberation Serif';font-size:44px;color:#ffd100;text-shadow:2px 2px 0 #000;opacity:.85">Orgrimmar</div>
<div class="chat" style="left:40px;top:380px;width:640px">
<div><span class="p">[MageKit]</span> <span class="w">Buy reagents: Arcane Powder 3/20, Rune of Portals 0/5</span></div>
<div class="gr">[General] Trade - City: WTB Arcane Powder</div></div>
<div class="label" style="left:40px;top:560px">Macros</div>
<div class="abar big" style="left:40px;top:600px">
 <div class="slot">${ic('healthstone', '2', 64)}<span class="k">4</span><span class="mn">MK Health</span></div>
 <div class="slot">${ic('ruby', '1', 64)}<span class="k">5</span><span class="mn">MK Mana</span></div>
 <div class="slot">${ic('port', '', 64)}<span class="k">6</span><span class="mn">MK Portals</span></div></div>
<div class="tt" style="left:390px;top:600px;min-width:0"><div class="t">MK Mana</div><div class="w">${ic('ruby')}Mana Ruby, then ${ic('mp')}Major Mana Potion</div><div class="gr">Whatever is off cooldown goes first.</div></div>
</div>`, 'Macros and reminders', 'The little things, handled', [
  '<b>MK Mana</b>: your biggest mana gem, then your biggest mana potion.',
  '<b>MK Health</b>: your best Healthstone, then your biggest healing potion.',
  'Each shows the icon and count of what it will use. Drag them from the options page.',
  'Walk into a capital low on <b>Arcane Powder or runes</b> and MageKit reminds you, once per visit.',
]);

// ---------------------------------------------------------------- range label
const rpill = (txt, col, glow, yd, big) => `<span style="display:inline-flex;align-items:center;gap:10px;padding:${big ? '10px 20px' : '7px 16px'};border-radius:13px;font-size:${big ? 24 : 19}px;font-weight:bold;
 background:linear-gradient(180deg,rgba(52,46,66,.80) 0%,rgba(20,18,28,.82) 100%);box-shadow:inset 0 1px 0 rgba(255,255,255,.14),0 0 ${big ? 20 : 16}px ${glow}">
 <span style="color:${col}">${txt}</span>${yd ? `<span style="font-size:${big ? 17 : 15}px;color:#b6b0c4;font-weight:normal">${yd}</span>` : ''}</span>`;
const RG = { r: ['#f0a094', 'rgba(220,90,80,.55)'], g: ['#a6e8b0', 'rgba(90,205,120,.5)'], y: ['#f2d27a', 'rgba(235,195,85,.5)'], b: ['#8cbcff', 'rgba(110,160,255,.5)'], gr: ['#a8a4b0', 'rgba(150,145,160,.4)'] };
const tframe = (x, y, name, color) => `<div class="pf" style="position:absolute;left:${x}px;top:${y}px"><div class="pt" style="background:radial-gradient(circle at 40% 35%,#fff 0%,${color} 30%,#222 95%)"></div>
<div class="bars"><div class="nm" style="color:${color === '#ff5555' ? '#ff7a66' : '#fff'}">${name}</div><div class="hpb"></div><div class="${color === '#ff5555' ? 'rb' : 'mpb'}"></div></div></div>`;
const rring = (col, txt) => `<div style="position:relative;width:170px;height:78px;margin:0 auto;overflow:hidden">
<div style="position:absolute;left:10px;top:-42px;width:150px;height:84px;border-radius:50%;border:3px solid ${col};box-shadow:0 0 14px ${col},inset 0 0 10px ${col};opacity:.85"></div></div>
<div style="text-align:center;margin-top:-30px;font-size:18px;font-weight:bold;color:${col};text-shadow:0 1px 2px #000">${txt}</div>`;
slides['09-range'] = page(`<div class="scene grass">
${tframe(30, 26, 'Furkan', '#69ccf0')}${tframe(350, 26, 'Defias Pillager', '#ff5555')}
<div style="position:absolute;left:452px;top:216px;width:76px;height:64px;border-radius:36px 36px 12px 12px;background:linear-gradient(#8b5a2b,#3b240f);box-shadow:0 0 0 2px #000"></div>
<div style="position:absolute;left:438px;top:262px;width:104px;height:34px;border:3px solid rgba(255,60,60,.8);border-radius:50%"></div>
<div style="position:absolute;left:466px;top:470px;width:48px;height:96px;border-radius:24px 24px 9px 9px;background:linear-gradient(#a78bfa,#4c1d95);box-shadow:0 0 0 2px #000"></div>
<div style="position:absolute;left:490px;top:300px;height:165px;border-left:2px dashed rgba(255,255,255,.25)"></div>
<div style="position:absolute;left:490px;top:588px;transform:translateX(-50%)">${rpill('8-30 yd', RG.g[0], RG.g[1], '', true)}</div>
<div style="position:absolute;left:640px;top:640px;transform:translateX(-50%)"><span style="display:inline-flex;align-items:center;gap:8px;padding:6px 12px;border-radius:12px;font-weight:bold;font-size:18px;color:#8cbcff;background:linear-gradient(180deg,rgba(52,46,66,.85),rgba(20,18,28,.88));box-shadow:inset 0 1px 0 rgba(255,255,255,.14),0 0 14px rgba(110,160,255,.5)"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#e6f3ff,#3b82f6 70%,#0b2a5a);box-shadow:0 0 0 1px #000"></span> 2 <span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#fff,#c084fc 55%,#3b0764);box-shadow:0 0 0 1px #000"></span> 3</span></div>
<div class="label" style="left:40px;top:666px">Profiles</div>
<div style="position:absolute;left:40px;top:698px;display:flex;gap:12px">
 <div style="display:flex;align-items:center;gap:8px;padding:6px 10px;border:2px solid #4a4a55;border-radius:4px;background:rgba(12,12,16,.85);font-size:16px;color:#fff"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#fff,#c084fc 55%,#3b0764);box-shadow:0 0 0 1px #000"></span>Arcane</div><div style="display:flex;align-items:center;gap:8px;padding:6px 10px;border:2px solid #4a4a55;border-radius:4px;background:rgba(12,12,16,.85);font-size:16px;color:#fff"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#fff3c4,#f97316 60%,#7c2d12);box-shadow:0 0 0 1px #000"></span>Fire</div><div style="display:flex;align-items:center;gap:8px;padding:6px 10px;border:2px solid #ffd100;border-radius:4px;background:rgba(12,12,16,.85);font-size:16px;color:#fff"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#e0f2fe,#38bdf8 60%,#0c4a6e);box-shadow:0 0 0 1px #000"></span>Frost</div>
</div>
<div class="label" style="left:40px;top:762px">Colors by distance</div>
<div style="position:absolute;left:40px;top:828px;width:900px;height:58px">
 <div style="position:absolute;left:0;top:26px;width:900px;height:22px;display:flex;border-radius:3px;overflow:hidden">
  <div style="width:160px;background:#8cbcff"></div><div style="width:40px;background:#66d9d9"></div><div style="width:400px;background:#a6e8b0"></div><div style="width:100px;background:#f0a094"></div><div style="flex:1;background:rgba(168,164,176,.55)"></div>
 </div>
 <div style="position:absolute;left:159px;top:22px;width:2px;height:30px;background:#fff"></div><div style="position:absolute;left:154px;top:48px;width:11px;height:11px;background:#ffd100;transform:rotate(45deg)"></div><div style="position:absolute;left:199px;top:22px;width:2px;height:30px;background:#fff"></div><div style="position:absolute;left:194px;top:48px;width:11px;height:11px;background:#ffd100;transform:rotate(45deg)"></div><div style="position:absolute;left:599px;top:22px;width:2px;height:30px;background:#fff"></div><div style="position:absolute;left:594px;top:48px;width:11px;height:11px;background:#ffd100;transform:rotate(45deg)"></div><div style="position:absolute;left:699px;top:22px;width:2px;height:30px;background:#fff"></div><div style="position:absolute;left:694px;top:48px;width:11px;height:11px;background:#ffd100;transform:rotate(45deg)"></div>
 <div style="position:absolute;left:148px;top:-12px"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#e6f3ff,#3b82f6 70%,#0b2a5a);box-shadow:0 0 0 1px #000"></span></div><div style="position:absolute;left:188px;top:-6px"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#fff,#c084fc 55%,#3b0764);box-shadow:0 0 0 1px #000"></span></div><div style="position:absolute;left:388px;top:-12px"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#fff3c4,#f97316 60%,#7c2d12);box-shadow:0 0 0 1px #000"></span></div><div style="position:absolute;left:588px;top:-6px"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#e0f2fe,#38bdf8 60%,#0c4a6e);box-shadow:0 0 0 1px #000"></span></div><div style="position:absolute;left:688px;top:-12px"><span style="display:inline-block;width:24px;height:24px;border-radius:6px;vertical-align:middle;background:radial-gradient(circle,#fff3c4,#f97316 60%,#7c2d12);box-shadow:0 0 0 1px #000"></span></div>
</div>
</div>`, 'Range', 'Know your distance', [
  'Target an enemy and a small label under you shows <b>how far it is</b>, in yards.',
  '<b>Profiles</b> for Arcane, Fire and Frost set your colors and counts in one click.',
  'Drag the edges on the <b>distance ruler</b>. Your spells sit on it at their ranges.',
  '<b>Close range counts</b>: how many enemies are in Frost Nova, Arcane Explosion or Cone of Cold range.',
]);

// ---------------------------------------------------------------- remove curse
const dpf = (name, cls, pw, buffs, curse, hp = 100) => pf(name, cls, pw, buffs, hp).replace('<div class="bf">',
  `<div class="bf">${curse ? `<span class="ic cursed" style="width:14px;height:14px;border:1px solid #c040ff;box-shadow:0 0 6px #c040ff"></span>` : ''}`);
slides['10-remove-curse'] = page(`<div class="scene night">
<div style="position:absolute;left:60px;top:70px">
${dpf('Aldrin', 'mage', 'mpb', ['ma', 'ai'], false)}${dpf('Brakka', 'warrior', 'rb', ['ai'], true, 76)}${dpf('Lunessa', 'priest', 'mpb', ['ai'], false)}${dpf('Vex', 'rogue', 'eb', ['ai'], true, 64)}${dpf('Torvald', 'hunter', 'mpb', ['ai'], false)}
<div style="margin-top:6px">${qb('decurse', '<span style="color:#c79c6e">Brakka</span>', 'Curse of Recklessness')}${queue([['decurse', 1], ['amp', 5]])}</div></div>
<div class="tt" style="left:410px;top:120px">
<div class="t">MageKit Quick Buff</div><div class="w">Click: Remove Lesser Curse on Brakka</div><div class="sp"></div>
<div class="y">Cursed (2):</div><div>&nbsp;&nbsp;<span style="color:#c79c6e">Brakka</span> <span class="gr">Curse of Recklessness</span></div><div>&nbsp;&nbsp;<span style="color:#fff569">Vex</span> <span class="gr">Curse of Weakness</span></div><div class="sp"></div>
<div class="gr">Right-click: options</div></div>
<div class="win" style="left:410px;top:470px;width:530px;padding:16px 18px">
<div class="hdr" style="margin-top:0">Quick Buff order</div>
<table style="width:100%"><tr><th></th><th>Solo</th><th>Group</th><th>Dungeon</th><th>Raid</th></tr>
<tr><td><span class="gr">1.</span> ${ic('decurse', '', 22)} Remove Lesser Curse</td><td><span class="cb on"></span></td><td><span class="cb on"></span></td><td><span class="cb on"></span></td><td><span class="cb on"></span></td></tr>
<tr><td><span class="gr">2.</span> ${ic('ai', '', 22)} Arcane Intellect</td><td><span class="cb on"></span></td><td><span class="cb on"></span></td><td><span class="cb on"></span></td><td><span class="cb on"></span></td></tr>
<tr><td><span class="gr">3.</span> ${ic('ma', '', 22)} Mage Armor</td><td><span class="cb on"></span></td><td><span class="cb on"></span></td><td><span class="cb on"></span></td><td><span class="cb on"></span></td></tr>
</table></div>
</div>`, 'Remove curses', 'Curses off first', [
  'When you or a party member has a <b>curse</b>, Quick Buff casts <b>Remove Lesser Curse</b> on them.',
  'The button names the person and the curse. The row under it counts who else is cursed.',
  'It is a step in your <b>Quick Buff order</b>: first by default, drag it lower if you like.',
  'Tick it for <b>Solo, Group, Dungeon and Raid</b>. Works between pulls, like the rest of the button.',
]);

// ---------------------------------------------------------------- barrier bar
// Same shape as Barrier.lua: 16 segments on a curve, 60 pieces of time line outside.
const mix = (hex, t) => { const n = parseInt(hex.slice(1), 16); const c = [n >> 16, (n >> 8) & 255, n & 255].map(v => Math.round(v + (255 - v) * t)); return `rgb(${c.join(',')})`; };
const barrier = (col, time, left, num, icon, k = 1, side = 'left') => {
  const H = 150, N = 16, P = 60, BULGE = 14, SEG = 14, W = 60;
  const cx = (t) => { const bow = BULGE * (1 - (2 * t - 1) ** 2); const x = BULGE / 2 - bow; return side === 'right' ? -x : x; };
  const out = side === 'right' ? 1 : -1;
  let h = `<div style="position:relative;width:${W * k}px;height:${(H + 30) * k}px">`;
  for (let i = 1; i <= N; i++) {
    const t = (i - 0.5) / N, x = W / 2 + cx(t), y = H - t * H, hh = H / N - 2;
    const f = Math.max(0, Math.min(1, left * N - (i - 1)));
    h += `<div style="position:absolute;left:${(x - SEG / 2) * k}px;top:${(y - hh / 2) * k}px;width:${SEG * k}px;height:${hh * k}px;background:rgba(0,0,0,.45);border-radius:${1.5 * k}px;overflow:hidden">
<div style="position:absolute;${side === 'right' ? 'right' : 'left'}:0;top:0;bottom:0;width:${f * 100}%;background:${col};opacity:.92;box-shadow:0 0 ${4 * k}px ${col}"></div></div>`;
  }
  for (let j = 1; j <= P; j++) {
    const t = (j - 0.5) / P; if (t > time) break;
    const x = W / 2 + cx(t) + out * (SEG / 2 + 5), y = H - t * H, hh = H / P + 0.6;
    h += `<div style="position:absolute;left:${(x - 1.25) * k}px;top:${(y - hh / 2) * k}px;width:${2.5 * k}px;height:${hh * k}px;background:${mix(col, .45)};opacity:.9"></div>`;
  }
  const ix = W / 2 + cx(0) - out * 10;
  h += `<div style="position:absolute;left:${(ix - 8) * k}px;top:${(H + 6) * k}px;display:flex;align-items:center;gap:${3 * k}px"><span class="ic ${icon}" style="width:${16 * k}px;height:${16 * k}px;border:none;border-radius:50%"></span><span style="font-size:${11 * k}px;font-weight:bold;color:${col};text-shadow:0 1px 2px #000">${num}</span></div>`;
  return h + '</div>';
};
slides['11-barrier'] = page(`<div class="scene night">
${tframe(30, 26, 'Furkan', '#69ccf0')}${tframe(350, 26, 'Blackrock Sorcerer', '#ff5555')}
<div style="position:absolute;left:470px;top:330px;width:62px;height:124px;border-radius:31px 31px 12px 12px;background:linear-gradient(#a78bfa,#4c1d95);box-shadow:0 0 0 2px #000, 0 0 40px rgba(125,211,252,.35)"></div>
<div style="position:absolute;left:330px;top:250px">${barrier('#9ee6a8', .7, .6, 491, 'ice', 2)}</div>
<div class="cap" style="left:90px;top:300px">Time left</div>
<div class="cap" style="left:96px;top:420px">Damage it can still take</div>
<div class="label" style="left:40px;top:640px">Wards get their own color</div>
<div style="position:absolute;left:40px;top:680px;display:flex;gap:70px;align-items:flex-end">
 <div style="text-align:center">${barrier('#ff8c40', .45, .8, 700, 'fed', .9)}<div class="gr" style="font-size:15px;margin-top:4px">Fire Ward</div></div>
 <div style="text-align:center">${barrier('#73bfff', .9, .35, 306, 'ice', .9)}<div class="gr" style="font-size:15px;margin-top:4px">Frost Ward</div></div>
 <div style="text-align:center">${barrier('#9ee6a8', .5, .5, 285, 'ma', .9)}<div class="gr" style="font-size:15px;margin-top:4px">Mana Shield</div></div>
</div>
</div>`, 'Barrier', 'See your shield hold', [
  'Cast <b>Ice Barrier, Mana Shield, Fire Ward or Frost Ward</b> and a curved bar shows up beside you.',
  'The <b>outer line</b> is the time left. The <b>segments</b> are the damage it can still take.',
  '<b>Fire Ward</b> turns orange, <b>Frost Ward</b> blue. Pick your own colors on the Barrier page.',
  'Drag it anywhere, flip which way it curves, or hide the number.',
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
