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

/* Quick Buff box (Glass, as in game) */
.qbw { position: absolute; }
.qb { position: relative; width: 320px; height: 60px; border-radius: 12px;
  background: linear-gradient(180deg, rgba(44,44,56,.90) 0%, rgba(24,24,32,.92) 100%);
  box-shadow: inset 0 1px 0 rgba(255,255,255,.12), 0 6px 18px rgba(0,0,0,.55);
  display: flex; align-items: center; padding: 6px 8px; gap: 12px; }
.qb:has(+ .queue), .qb:has(+ .strip) { border-radius: 12px 12px 0 0; }
.qb .ic { width: 46px; height: 46px; border: none; border-radius: 6px; }
.qb .who { font-size: 20px; color: #f3f0f8; white-space: nowrap; letter-spacing: .3px; }
.qb .more { font-size: 19px; color: #c9c6d0; margin-top: 2px; white-space: nowrap; letter-spacing: .3px; }
.qb .y { color: #f2d27a; } .qb .gr { color: #9c96aa; } .qb .r { color: #e8968a; }
.qb.combat { background: linear-gradient(180deg, rgba(72,40,44,.85) 0%, rgba(32,18,22,.88) 100%);
  box-shadow: inset 0 1px 0 rgba(255,255,255,.12), 0 6px 18px rgba(0,0,0,.55); }
.queue { width: 320px; height: 42px; display: flex; align-items: center; gap: 5px; padding: 0 8px;
  background: rgba(22,22,30,.92); border-top: 2px solid rgba(255,255,255,.10); border-radius: 0 0 12px 12px;
  box-shadow: 0 6px 18px rgba(0,0,0,.55); font-size: 18px; color: #c9c6d0; letter-spacing: .3px; }
.queue .ic { width: 30px; height: 30px; border: none; border-radius: 5px; }
.queue .ic .n { font-size: 12px; }
.strip { width: 320px; height: 56px; display: flex; background: transparent; border: 2px solid rgba(118,112,133,.75); border-radius: 12px; }
.strip .s { flex: 1; display: flex; align-items: center; justify-content: center; gap: 7px; font-size: 18px; font-weight: bold; color: #eee; }
.strip .s + .s { border-left: 1px solid rgba(255,255,255,.07); }
.strip .r { color: #f0a094; }
.strip .ic { width: 30px; height: 30px; border: none; border-radius: 6px; }

/* WoW options window (as in game) */
.wwin { position: absolute; background: rgba(14,14,16,.96); border: 2px solid #5a5a60; border-radius: 6px; box-shadow: 0 8px 30px rgba(0,0,0,.7); padding: 20px 22px; color: #fff; }
.wwin h2 { font-family: 'Liberation Serif', Georgia, serif; font-size: 34px; color: #ffd100; font-weight: normal; margin-bottom: 2px; text-shadow: 1px 1px 0 #000; }
.wwin .sub { font-size: 15px; color: #eee; margin-bottom: 14px; }
.wh { display: flex; align-items: center; font-size: 17px; color: #ffd100; margin-bottom: 6px; }
.wh .now { width: 314px; padding-left: 60px; color: #eee; font-size: 15px; }
.wh .now .y { color: #ffd100; }
.wh .c, .wr .c { width: 66px; text-align: center; flex: none; }
.ws { display: flex; align-items: center; background: rgba(30,30,34,.92); border: 2px solid #46464c; border-radius: 4px; padding: 3px 8px 3px 6px; margin-bottom: 6px; }
.ws.drag { background: #3b2d61; border-color: #c9b6ff; transform: translateX(14px) rotate(-.5deg); box-shadow: 0 8px 22px rgba(0,0,0,.7); }
.ws .grip { width: 12px; display: grid; grid-template-columns: 4px 4px; gap: 4px; flex: none; }
.ws .grip i { width: 4px; height: 4px; background: #9a9a9a; border-radius: 1px; }
.ws .no { width: 36px; flex: none; text-align: right; padding-right: 8px; font-family: 'Liberation Serif', serif; font-size: 22px; color: #ffd100; align-self: flex-start; margin-top: 3px; }
.ws .rows { flex: 1; }
.ws .ud { display: flex; gap: 6px; flex: none; }
.ws .ud span { width: 22px; height: 22px; border-radius: 50%; background: radial-gradient(circle at 40% 35%, #6a6a6a, #2a2a2a); border: 1px solid #000; color: #ffd100; font-size: 11px; display: flex; align-items: center; justify-content: center; }
.wr { display: flex; align-items: center; height: 33px; font-size: 17px; letter-spacing: .3px; }
.wr .nm { width: 250px; flex: none; display: flex; align-items: center; gap: 9px; white-space: nowrap; }
.wr .nm .ic { width: 26px; height: 26px; border: 1px solid #000; border-radius: 2px; }
.wr .every { width: 264px; flex: none; text-align: center; color: #8a8a8a; font-size: 14px; }
.wr .set { flex: 1; display: flex; justify-content: center; }
.wcb { display: inline-block; width: 22px; height: 22px; border: 2px solid #5c5c5c; border-radius: 3px; background: #121214; position: relative; vertical-align: middle; box-shadow: inset 0 0 4px #000; }
.wcb.on::after { content: '✔'; position: absolute; left: 1px; top: -7px; font-size: 22px; color: #ffd100; text-shadow: 0 0 2px #000; }
.wstp { display: inline-flex; align-items: center; gap: 8px; color: #ffd100; font-size: 16px; text-align: center; line-height: 1.05; }
.wstp b { width: 20px; height: 20px; border: 1px solid #7a6a2a; border-radius: 3px; background: #1c1a10; color: #ffd100; font-size: 10px; display: flex; align-items: center; justify-content: center; font-weight: normal; }

/* party frames */
.pf { width: 320px; height: 62px; display: flex; align-items: center; gap: 8px; margin-bottom: 10px; }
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
function wheel(size = 640) {
  // As in game (Alliance mage): three cities, thin lavender rings with ticks,
  // teleports on the inner ring, portals on the outer one, Hearthstone in the middle.
  const c = size / 2, Rr = size * .40, R0 = Rr * .46, Rm = Rr * .73, ir = size * .052;
  const cities = [['Stormwind', -90, ['#3b82f6', '#e0f2fe']], ['Ironforge', 30, ['#2563eb', '#dbeafe']], ['Darnassus', 150, ['#7e22ce', '#f3e8ff']]];
  const P = (r, deg) => [c + r * Math.cos(deg * Math.PI / 180), c + r * Math.sin(deg * Math.PI / 180)];
  let s = `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" style="overflow:visible"><defs>
  <filter id="wgl"><feGaussianBlur stdDeviation="2.2" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
  <radialGradient id="whs" cx="40%" cy="35%"><stop offset="0" stop-color="#fff"/><stop offset=".45" stop-color="#9aa6b5"/><stop offset="1" stop-color="#1e2733"/></radialGradient></defs>`;
  const L = '#c9b8ff';
  for (const r of [R0, Rm, Rr]) s += `<circle cx="${c}" cy="${c}" r="${r}" fill="none" stroke="${L}" stroke-width="${size * .004}" opacity=".85" filter="url(#wgl)"/>`;
  for (const a of [-150, -30, 90]) { const [x0, y0] = P(R0, a), [x1, y1] = P(Rr, a); s += `<line x1="${x0}" y1="${y0}" x2="${x1}" y2="${y1}" stroke="${L}" stroke-width="${size * .003}" opacity=".55"/>`; }
  for (let t = 0; t < 72; t++) { const a = t * 5, l = t % 6 === 0 ? size * .03 : size * .012; const [x0, y0] = P(Rr, a), [x1, y1] = P(Rr + l, a); s += `<line x1="${x0}" y1="${y0}" x2="${x1}" y2="${y1}" stroke="${L}" stroke-width="${size * .003}" opacity=".8"/>`; }
  const orb = (x, y, kind, col) => {
    const art = kind === 'P'
      ? `<path d="M${x} ${y - ir * .55} C ${x + ir * .7} ${y - ir * .5}, ${x + ir * .45} ${y + ir * .2}, ${x} ${y} C ${x - ir * .45} ${y - ir * .2}, ${x - ir * .1} ${y + ir * .6}, ${x + ir * .55} ${y + ir * .45} M${x - ir * .6} ${y + ir * .1} C ${x - ir * .5} ${y - ir * .6}, ${x + ir * .1} ${y - ir * .7}, ${x + ir * .2} ${y - ir * .3}" fill="none" stroke="${col[1]}" stroke-width="${ir * .16}" stroke-linecap="round" opacity=".9"/>`
      : `<path d="M${x - ir * .8} ${y + ir * .3} Q ${x - ir * .3} ${y - ir * .5} ${x} ${y - ir * .05} T ${x + ir * .8} ${y - ir * .25} L ${x + ir * .8} ${y + ir * .8} L ${x - ir * .8} ${y + ir * .8} Z" fill="#3f7d3a" opacity=".9"/><circle cx="${x + ir * .2}" cy="${y - ir * .45}" r="${ir * .28}" fill="#e8f5d0" opacity=".8"/>`;
    return `<g><clipPath id="cl${Math.round(x)}${Math.round(y)}"><circle cx="${x}" cy="${y}" r="${ir}"/></clipPath>
<circle cx="${x}" cy="${y}" r="${ir}" fill="${kind === 'P' ? col[0] : '#6fb0d8'}"/>
<g clip-path="url(#cl${Math.round(x)}${Math.round(y)})">${art}<circle cx="${x - ir * .35}" cy="${y - ir * .45}" r="${ir * .55}" fill="rgba(255,255,255,.18)"/></g>
<circle cx="${x}" cy="${y}" r="${ir}" fill="none" stroke="#c9a04a" stroke-width="${size * .008}"/><circle cx="${x}" cy="${y}" r="${ir + size * .006}" fill="none" stroke="#000" stroke-width="${size * .003}" opacity=".7"/></g>`;
  };
  for (const [name, a, col] of cities) {
    const [tx, ty] = P(R0, a), [px, py] = P(Rr * .8, a), [lx, ly] = P(Rr + size * .085, a);
    s += orb(tx, ty, 'T', col) + orb(px, py, 'P', col);
    s += `<text x="${lx}" y="${ly + size * .012}" text-anchor="middle" font-size="${size * .033}" fill="#ffd100" stroke="#000" stroke-width="${size * .006}" paint-order="stroke" font-family="Liberation Serif" font-weight="bold">${name}</text>`;
  }
  s += `<circle cx="${c}" cy="${c}" r="${ir * .95}" fill="url(#whs)"/><path d="M${c - ir * .5} ${c + ir * .1} Q ${c} ${c - ir * .7} ${c + ir * .5} ${c + ir * .1}" fill="none" stroke="#2b3440" stroke-width="${ir * .18}"/>
<circle cx="${c}" cy="${c}" r="${ir * .95}" fill="none" stroke="#c9a04a" stroke-width="${size * .008}"/>`;
  s += `<text x="${c}" y="${c + ir + size * .04}" text-anchor="middle" font-size="${size * .03}" fill="#fff" stroke="#000" stroke-width="${size * .005}" paint-order="stroke" font-family="Liberation Serif">Gadgetzan</text>`;
  s += `<text x="${c}" y="${c + ir + size * .075}" text-anchor="middle" font-size="${size * .027}" fill="#e8e8e8" stroke="#000" stroke-width="${size * .005}" paint-order="stroke" font-family="Liberation Serif">Tanaris</text>`;
  return s + '</svg>';
}

// ---------------------------------------------------------------- slides
const party = (bf) => pf('Aldrin', 'mage', 'mpb', bf[0]) + pf('Brakka', 'warrior', 'rb', bf[1], 92) + pf('Lunessa', 'priest', 'mpb', bf[2]) + pf('Vex', 'rogue', 'eb', bf[3], 80) + pf('Torvald', 'hunter', 'mpb', bf[4]);

const slides = {};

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

slides['05-conjure'] = page(`<div class="scene">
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

slides['06-xp-bonus'] = page(`<div class="scene grass">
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

slides['09-portal-ring'] = page(`<div class="scene night">
<div style="position:absolute;left:170px;top:90px">${wheel(640)}</div>
<div class="abar" style="left:360px;top:790px">
 <div class="slot">${ic('port', '', 64)}<span class="k">1</span><span class="mn">MK Portals</span></div>
 <div class="slot empty"></div><div class="slot empty"></div><div class="slot empty"></div></div>
</div>`, 'Portal ring', 'Every teleport and portal in one wheel', [
  'Click the <b>MK Portals</b> macro and a ring opens in the middle of your screen.',
  '<b>Teleports inside, portals outside</b>, city names around the edge.',
  'Hover a spell for its name and your <b>rune count</b>. No rune? It is greyed out.',
  'Your <b>Hearthstone</b> sits in the center, with where it goes and its cooldown.',
]);

slides['11-macros'] = page(`<div class="scene stone">
<div class="rw" style="top:150px">Buy reagents: Arcane Powder 3/20, Rune of Portals 0/5</div>
<div style="position:absolute;left:0;right:0;top:240px;text-align:center;font-family:'Liberation Serif';font-size:44px;color:#ffd100;text-shadow:2px 2px 0 #000;opacity:.85">Stormwind</div>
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

const mix = (hex, t) => { const n = parseInt(hex.slice(1), 16); const c = [n >> 16, (n >> 8) & 255, n & 255].map(v => Math.round(v + (255 - v) * t)); return `rgb(${c.join(',')})`; };
const tframe = (x, y, name, color) => `<div class="pf" style="position:absolute;left:${x}px;top:${y}px"><div class="pt" style="background:radial-gradient(circle at 40% 35%,#fff 0%,${color} 30%,#222 95%)"></div>
<div class="bars"><div class="nm" style="color:${color === '#ff5555' ? '#ff7a66' : '#fff'}">${name}</div><div class="hpb"></div><div class="${color === '#ff5555' ? 'rb' : 'mpb'}"></div></div></div>`;
// ---------------------------------------------------------------- shared bits for the newer slides
const ICOL = (c) => `<span style="display:inline-block;width:26px;height:26px;border-radius:5px;vertical-align:middle;background:${c};box-shadow:0 0 0 1px #000"></span>`;
const NOVA = 'radial-gradient(circle,#e6f3ff,#3b82f6 70%,#0b2a5a)', AE = 'radial-gradient(circle,#fff,#c084fc 55%,#3b0764)',
  FIRE = 'radial-gradient(circle,#fff3c4,#f97316 60%,#7c2d12)', FROST = 'radial-gradient(circle,#e0f2fe,#38bdf8 60%,#0c4a6e)';
// A simple standing mage seen from behind (scene figure).
const mage = (x, y, k = 1, glow = '') => `<div style="position:absolute;left:${x}px;top:${y}px;width:${60 * k}px;height:${130 * k}px">
<div style="position:absolute;left:${16 * k}px;top:0;width:${28 * k}px;height:${28 * k}px;border-radius:50%;background:radial-gradient(circle at 40% 35%,#f1c9a5,#8a5a3a);box-shadow:0 0 0 2px #000"></div>
<div style="position:absolute;left:${10 * k}px;top:${-6 * k}px;width:${40 * k}px;height:${18 * k}px;border-radius:${20 * k}px ${20 * k}px 4px 4px;background:linear-gradient(#a78bfa,#5b21b6);box-shadow:0 0 0 2px #000"></div>
<div style="position:absolute;left:0;top:${26 * k}px;width:${60 * k}px;height:${104 * k}px;border-radius:${26 * k}px ${26 * k}px ${8 * k}px ${8 * k}px;background:linear-gradient(#7c3aed,#3b0f7a);box-shadow:0 0 0 2px #000${glow ? ',' + glow : ''}"></div></div>`;
const enemy = (x, y, k = 1) => `<div style="position:absolute;left:${x}px;top:${y}px;width:${76 * k}px;height:${64 * k}px;border-radius:${36 * k}px ${36 * k}px ${12 * k}px ${12 * k}px;background:linear-gradient(#8b5a2b,#3b240f);box-shadow:0 0 0 2px #000"></div>
<div style="position:absolute;left:${x - 14 * k}px;top:${y + 46 * k}px;width:${104 * k}px;height:${34 * k}px;border:3px solid rgba(255,60,60,.8);border-radius:50%"></div>`;

// ---------------------------------------------------------------- barrier arc (same geometry as Barrier.lua)
// H 150 tall, arc of 2 x 50 deg, boxes 11 wide with 3 px gaps, time line 2.5 wide 4 px outside.
const barrierArc = ({ col, n = 4, left = 1, time = 1, num = '', icon = 'ice', k = 1, side = 'right', red = false }) => {
  const H = 150, ARC = 50 * Math.PI / 180, SEG = 11, GAP = 3, LGAP = 4, LW = 2.5;
  const R = H / (2 * Math.sin(ARC)), CX = R * (1 + Math.cos(ARC)) / 2;
  const W = 80, PADY = 6;
  const pt = (t, out = 0) => { const th = (2 * t - 1) * ARC, r = R + out; let x = CX - r * Math.cos(th); if (side === 'right') x = -x; return [W / 2 + x, PADY + H / 2 - r * Math.sin(th)]; };
  const band = (t0, t1, r0, r1) => { const N = 24; const a = [], b = [];
    for (let i = 0; i <= N; i++) { const t = t0 + (t1 - t0) * i / N; a.push(pt(t, r0)); b.push(pt(t, r1)); }
    return 'M' + a.map(p => p.map(v => v.toFixed(2)).join(' ')).join(' L') + ' L' + b.reverse().map(p => p.map(v => v.toFixed(2)).join(' ')).join(' L') + ' Z'; };
  const c = red ? '#ff4d4d' : col;
  let g = '';
  const gap = GAP / H;
  for (let i = 0; i < n; i++) {
    const t0 = i / n, t1 = (i + 1) / n - (i < n - 1 ? gap : 0);
    g += `<path d="${band(t0, t1, -SEG / 2, SEG / 2)}" fill="rgba(0,0,0,.45)"/>`;
    const f = Math.max(0, Math.min(1, left * n - i));
    if (f > 0) g += `<path d="${band(t0, t0 + (t1 - t0) * f, -SEG / 2, SEG / 2)}" fill="${c}" opacity=".95"/>`;
  }
  const lo = SEG / 2 + LGAP;
  if (time > 0) g += `<path d="${band(0, time, lo, lo + LW)}" fill="${mix(c, .35)}" opacity=".95"/>`;
  const [bx, by] = pt(0);
  const svg = `<svg width="${W * k}" height="${(H + PADY * 2) * k}" viewBox="0 0 ${W} ${H + PADY * 2}" style="position:absolute;left:0;top:0;overflow:visible;filter:drop-shadow(0 0 ${3 * k}px rgba(0,0,0,.6))">${g}</svg>`;
  const info = num === '' ? '' : `<div style="position:absolute;left:${(bx - 26) * k}px;top:${(by + 8) * k}px;display:flex;align-items:center;gap:${4 * k}px;white-space:nowrap">
<span class="ic ${icon}" style="width:${17 * k}px;height:${17 * k}px;border:none;border-radius:${4 * k}px"></span><span style="font-size:${15 * k}px;color:${mix(c, .55)};text-shadow:0 1px 2px #000;letter-spacing:.5px">${num}</span></div>`;
  return `<div style="position:relative;width:${W * k}px;height:${(H + PADY * 2 + 30) * k}px">${svg}${info}</div>`;
};

// ---------------------------------------------------------------- half ring under your feet
const halfRing = (col, txt, w = 300, pulse = false) => {
  const h = w * .32;
  return `<div style="position:relative;width:${w}px;height:${h + 60}px">
<svg width="${w}" height="${h + 10}" viewBox="0 0 ${w} ${h + 10}" style="position:absolute;left:0;top:0;overflow:visible">
<defs><filter id="rg${col.slice(1)}"><feGaussianBlur stdDeviation="3"/></filter></defs>
${pulse ? `<path d="M6 2 A ${w / 2 - 6} ${h} 0 0 0 ${w - 6} 2" fill="none" stroke="${col}" stroke-width="12" opacity=".35" filter="url(#rg${col.slice(1)})"/>` : ''}
<path d="M6 2 A ${w / 2 - 6} ${h} 0 0 0 ${w - 6} 2" fill="none" stroke="${col}" stroke-width="6" opacity=".55" filter="url(#rg${col.slice(1)})"/>
<path d="M6 2 A ${w / 2 - 6} ${h} 0 0 0 ${w - 6} 2" fill="none" stroke="${col}" stroke-width="2.5" opacity=".95"/></svg>
${txt ? `<div style="position:absolute;left:0;right:0;top:${h + 14}px;text-align:center;font-family:'Liberation Serif',serif;font-size:30px;color:${col};text-shadow:1px 1px 0 #000,0 0 6px rgba(0,0,0,.8);letter-spacing:1px">${txt}</div>` : ''}</div>`;
};
const novaLabel = (items) => `<span style="display:inline-flex;align-items:center;gap:8px;padding:5px 10px;border-radius:11px;font-size:18px;font-weight:bold;color:#dfe9ff;
 background:linear-gradient(180deg,rgba(44,44,56,.88),rgba(24,24,32,.9));box-shadow:inset 0 1px 0 rgba(255,255,255,.12)">${items.map(([bg, n]) => `${ICOL(bg)} ${n}`).join('&nbsp;')}</span>`;

// ---------------------------------------------------------------- Quick Buff options table (as in game)
const wcbs = (on) => on.map(o => `<span class="c"><span class="wcb ${o ? 'on' : ''}"></span></span>`).join('');
const wrow = (name, icon, on, set = '') => `<div class="wr"><span class="nm">${ic(icon)}${name}</span>${on ? wcbs(on) : '<span class="every">everywhere</span>'}<span class="set">${set}</span></div>`;
const wstep = (n, rows, cls = '') => `<div class="ws ${cls}"><span class="grip"><i></i><i></i><i></i><i></i><i></i><i></i></span><span class="no">${n}.</span><div class="rows">${rows}</div><span class="ud"><span>&#9650;</span><span>&#9660;</span></span></div>`;
const wstp = (t) => `<span class="wstp"><b>&#9664;</b>${t}<b>&#9654;</b></span>`;
const whead = (now = 'Group') => `<div class="wh"><span class="now">Now: <span class="y">${now}</span></span><span class="c">Solo</span><span class="c">Group</span><span class="c">Dungeon</span><span class="c">Raid</span></div>`;

// ---------------------------------------------------------------- slides
slides['01-overview'] = page(`<div class="scene">
<div class="label" style="left:60px;top:56px">Quick Buff</div>
<div class="qbw" style="left:60px;top:94px">${qb('ice', '<span style="color:#3fc7eb">Candle</span>', 'Ice Armor')}${queue([['decurse'], ['fed'], ['bag'], ['food'], ['water']], 5)}</div>
<div class="qbw" style="left:60px;top:236px">${allset(2, 40, 20)}</div>
<div class="label" style="left:60px;top:350px">Portal ring</div>
<div style="position:absolute;left:20px;top:380px">${wheel(500)}</div>
<div class="label" style="left:600px;top:56px">Barrier</div>
${mage(640, 170, 1.15)}
<div style="position:absolute;left:740px;top:120px">${barrierArc({ col: '#9ee6a8', n: 4, left: .85, time: .9, num: 390, icon: 'ice', k: 1.3 })}</div>
<div class="label" style="left:600px;top:470px">Range</div>
${mage(712, 520, 1)}
<div style="position:absolute;left:600px;top:655px">${halfRing('#7fd88a', '10-30', 260)}</div>
<div style="position:absolute;left:700px;top:694px">${novaLabel([[NOVA, 2]])}</div>
</div>`, 'MageKit for WoW Forever', 'One button for every mage chore', [
  '<b>Quick Buff</b>: one click or keybind casts your next missing buff, removes curses and conjures what you are low on.',
  '<b>Range</b>: how far your enemy is, on a half ring under your feet.',
  '<b>Barrier bar</b>: the time and damage left on Ice Barrier, Mana Shield and your wards.',
  '<b>Portal ring</b> with every teleport and portal, plus <b>MK Health</b> and <b>MK Mana</b> macros.',
]);

const dpf = (name, cls, pw, buffs, curse, hp = 100) => pf(name, cls, pw, buffs, hp).replace('<div class="bf">',
  `<div class="bf">${curse ? `<span class="ic cursed" style="width:14px;height:14px;border:1px solid #c040ff;box-shadow:0 0 6px #c040ff"></span>` : ''}`);
slides['04-remove-curse'] = page(`<div class="scene night">
<div style="position:absolute;left:60px;top:60px">
${dpf('Aldrin', 'mage', 'mpb', ['ma', 'ai'], false)}${dpf('Brakka', 'warrior', 'rb', ['ai'], true, 76)}${dpf('Lunessa', 'priest', 'mpb', ['ai'], false)}${dpf('Vex', 'rogue', 'eb', ['ai'], true, 64)}${dpf('Torvald', 'hunter', 'mpb', ['ai'], false)}
<div style="margin-top:6px">${qb('decurse', '<span style="color:#c79c6e">Brakka</span>', 'Curse of Recklessness')}${queue([['decurse', 1], ['amp', 5]])}</div></div>
<div class="tt" style="left:430px;top:110px">
<div class="t">MageKit Quick Buff</div><div class="w">Click: Remove Lesser Curse on Brakka</div><div class="sp"></div>
<div class="y">Cursed (2):</div><div>&nbsp;&nbsp;<span style="color:#c79c6e">Brakka</span> <span class="gr">Curse of Recklessness</span></div><div>&nbsp;&nbsp;<span style="color:#fff569">Vex</span> <span class="gr">Curse of Weakness</span></div><div class="sp"></div>
<div class="gr">Right-click: options</div></div>
<div class="wwin" style="left:30px;top:560px;width:920px;padding:16px 18px">
${whead('Group')}
${wstep(1, wrow('Remove Lesser Curse', 'decurse', [1, 1, 1, 1]))}
${wstep(2, wrow('Arcane Intellect', 'ai', [1, 1, 1, 1]) + wrow('Arcane Brilliance', 'ab', [1, 1, 1, 1], wstp('at 3<br>missing')))}
</div>
</div>`, 'Remove curses', 'Curses off first', [
  'When you or a party member has a <b>curse</b>, Quick Buff casts <b>Remove Lesser Curse</b> on them.',
  'The button names the person and the curse. The row under it counts who else is cursed.',
  'It is step 1 of your <b>Quick Buff</b> order. Drag it lower if buffs matter more to you.',
  'Tick it for <b>Solo, Group, Dungeon and Raid</b>. Works between pulls, like the rest of the button.',
]);

const ruler = `<div style="position:absolute;left:40px;top:832px;width:900px;height:58px">
 <div style="position:absolute;left:0;top:26px;width:900px;height:22px;display:flex;border-radius:3px;overflow:hidden">
  <div style="width:160px;background:#8cbcff"></div><div style="width:440px;background:#7fd88a"></div><div style="width:100px;background:#f0a094"></div><div style="flex:1;background:rgba(168,164,176,.55)"></div>
 </div>
 ${[159, 599, 699].map(x => `<div style="position:absolute;left:${x}px;top:22px;width:2px;height:30px;background:#fff"></div><div style="position:absolute;left:${x - 5}px;top:48px;width:11px;height:11px;background:#ffd100;transform:rotate(45deg)"></div>`).join('')}
 ${[[148, -12, NOVA], [188, -6, AE], [388, -12, FIRE], [588, -6, FROST], [688, -12, FIRE]].map(([x, y, bg]) => `<div style="position:absolute;left:${x}px;top:${y}px">${ICOL(bg)}</div>`).join('')}
</div>`;
const pbtn = (bg, t, on) => `<div style="display:flex;align-items:center;gap:8px;padding:6px 10px;border:2px solid ${on ? '#ffd100' : '#4a4a55'};border-radius:4px;background:rgba(12,12,16,.85);font-size:16px;color:#fff">${ICOL(bg)}${t}</div>`;
slides['07-range'] = page(`<div class="scene night">
${tframe(30, 26, 'Candle Burner', '#69ccf0')}${tframe(350, 26, 'Defias Pillager', '#ff5555')}
${enemy(260, 190)}
<div style="position:absolute;left:298px;top:270px;height:60px;border-left:2px dashed rgba(255,255,255,.22)"></div>
${mage(268, 332, 1.2)}
<div style="position:absolute;left:148px;top:440px">${halfRing('#7fd88a', '10-30', 300)}</div>
<div class="cap" style="left:470px;top:470px">Half ring under your feet</div>
<div class="label" style="left:640px;top:160px">Too close</div>
${mage(700, 200, .8)}
<div style="position:absolute;left:640px;top:296px">${halfRing('#8cbcff', '0-8', 190, true)}</div>
<div style="position:absolute;left:690px;top:318px">${novaLabel([[NOVA, 3]])}</div>
<div class="label" style="left:40px;top:660px">Or range text</div>
<div style="position:absolute;left:40px;top:696px"><span style="display:inline-flex;padding:7px 16px;border-radius:12px;font-size:20px;font-weight:bold;color:#a6e8b0;background:linear-gradient(180deg,rgba(44,44,56,.88),rgba(24,24,32,.9));box-shadow:inset 0 1px 0 rgba(255,255,255,.12)">20-30 yd</span></div>
<div class="label" style="left:420px;top:660px">Profiles</div>
<div style="position:absolute;left:420px;top:692px;display:flex;gap:12px">${pbtn(AE, 'Arcane')}${pbtn(FIRE, 'Fire')}${pbtn(FROST, 'Frost', true)}</div>
<div class="label" style="left:40px;top:772px">Colors by distance</div>
${ruler}
</div>`, 'Range', 'Know your distance', [
  'Target an enemy and a <b>half ring</b> under your feet shows <b>how far it is</b>. It pulses when the enemy is too close.',
  '<b>Close range counts</b>: how many enemies are in Frost Nova, Arcane Explosion or Cone of Cold range.',
  '<b>Profiles</b> for Arcane, Fire and Frost set your colors in one click.',
  'Drag the edges on the <b>distance ruler</b>. Your spells sit on it at their ranges.',
]);

slides['08-barrier'] = page(`<div class="scene night">
${tframe(30, 26, 'Candle Burner', '#69ccf0')}${tframe(350, 26, 'Blackrock Sorcerer', '#ff5555')}
${mage(250, 260, 1.7, '0 0 40px rgba(125,211,252,.35)')}
<div style="position:absolute;left:360px;top:180px">${barrierArc({ col: '#9ee6a8', n: 6, left: .72, time: .8, num: 512, icon: 'ice', k: 2.3 })}</div>
<div class="cap" style="left:600px;top:250px">Time left</div>
<div class="cap" style="left:600px;top:360px">One box per 100 damage</div>
<div class="cap" style="left:600px;top:470px">Icon and absorb left</div>
<div class="label" style="left:40px;top:640px">Wards</div>
<div style="position:absolute;left:40px;top:678px;display:flex;gap:44px;align-items:flex-start">
 <div style="text-align:center">${barrierArc({ col: '#ff8c40', n: 7, left: .6, time: .55, num: 412, icon: 'fed', k: .95 })}<div class="gr" style="font-size:15px">Fire Ward</div></div>
 <div style="text-align:center">${barrierArc({ col: '#73bfff', n: 7, left: .35, time: .8, num: 245, icon: 'ice', k: .95 })}<div class="gr" style="font-size:15px">Frost Ward</div></div>
 <div style="text-align:center">${barrierArc({ col: '#9ee6a8', n: 5, left: .5, time: .45, num: 285, icon: 'ma', k: .95 })}<div class="gr" style="font-size:15px">Mana Shield</div></div>
</div>
<div class="label" style="left:560px;top:640px">Broken</div>
<div style="position:absolute;left:600px;top:678px">
 <div style="position:absolute;left:-14px;top:0;opacity:.25">${barrierArc({ col: '#9ee6a8', n: 4, left: .6, time: .3, red: true, k: .95 })}</div>
 <div style="position:absolute;left:14px;top:0;opacity:.25">${barrierArc({ col: '#9ee6a8', n: 4, left: .6, time: .3, red: true, k: .95 })}</div>
 <div style="position:absolute;left:0;top:0;opacity:.9">${barrierArc({ col: '#9ee6a8', n: 4, left: .6, time: .3, red: true, k: .95 })}</div>
</div>
<div class="gr" style="position:absolute;left:700px;top:740px;font-size:16px;width:200px">Turns red, shakes<br>and fades</div>
</div>`, 'Barrier', 'See your shield hold', [
  'Cast <b>Ice Barrier, Mana Shield, Fire Ward or Frost Ward</b> and a curved bar shows up right of you.',
  '<b>One box per 100 damage</b> it can still take. The thin <b>outer line</b> is the time left.',
  '<b>Fire Ward</b> turns orange, <b>Frost Ward</b> blue. When it breaks, the bar turns red and shakes.',
  'Pick the side, size and colors on the <b>Barrier</b> options page.',
]);

slides['10-options'] = page(`<div class="scene ui">
<div class="wwin" style="left:26px;top:22px;width:928px;padding:16px 18px 10px">
<h2>MageKit Quick Buff</h2><div class="sub">Top goes first. Drag a step by its dots to move it. Tick where it runs.</div>
${whead('Solo')}
${wstep(1, wrow('Remove Lesser Curse', 'decurse', [1, 1, 1, 1]))}
${wstep(2, wrow('Arcane Intellect', 'ai', [1, 1, 1, 1]) + wrow('Arcane Brilliance', 'ab', [1, 1, 1, 1], wstp('at 3<br>missing')))}
${wstep(3, wrow('Mage Armor', 'ma', [0, 0, 1, 0]) + wrow('Ice Armor', 'ice', [1, 1, 0, 1]) + wrow('Frost Armor', 'ice', [0, 0, 0, 0]))}
${wstep(4, wrow('Conjure water', 'water', null, wstp('keep 10')), 'drag')}
${wstep(5, wrow('Amplify Magic', 'amp', [0, 0, 0, 0]) + wrow('Dampen Magic', 'amp', [1, 0, 0, 0]))}
${wstep(6, wrow('Mana Ruby', 'ruby', [0, 0, 0, 0]) + wrow('Mana Citrine', 'citrine', [1, 1, 1, 1]) + wrow('Mana Jade', 'jade', [0, 0, 0, 0]))}
${wstep(7, wrow('Conjure food', 'food', null, wstp('keep 10')))}
${wstep(8, wrow('Well Fed food', 'fed', [1, 1, 1, 1]))}
${wstep(9, wrow('Cozy Sleeping Bag', 'bag', [1, 1, 1, 1]))}
</div>
</div>`, 'Options', 'Every step in one table', [
  'Each box is a <b>Quick Buff step</b>, top to bottom in the order it runs.',
  '<b>Drag a step</b> by its dots, or use its arrows, to choose what comes first.',
  'Tick <b>Solo, Group, Dungeon or Raid</b> per row. Ice Armor solo, Mage Armor in dungeons? Done.',
  'Settings sit in the same row: <b>Brilliance at 3 missing</b>, keep 10 water.',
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
