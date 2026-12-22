// Draws the plain fabric band shown on the Band page. Needs Node and Playwright:
//   node render.js
const { chromium } = require('playwright');
const path = require('path');
const out = path.join(__dirname, '../../Wateen/Resources/Assets.xcassets/BandRender.imageset/band_render.png');
const W = 600, H = 900;
let knit = '';
for (let y = -20; y < H + 20; y += 9) for (let x = 0; x < 330; x += 12)
  knit += `<path d="M${x} ${y + (x / 12 % 2) * 4.5}l6 4 6-4" stroke="#8d99a6" stroke-opacity=".17" stroke-width="2.2" fill="none"/>`;
const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
<defs>
 <linearGradient id="f" x1="0" x2="1"><stop offset="0" stop-color="#0b0f13"/><stop offset=".22" stop-color="#2b333c"/><stop offset=".55" stop-color="#39434e"/><stop offset=".85" stop-color="#1a2026"/><stop offset="1" stop-color="#07090c"/></linearGradient>
 <linearGradient id="b" x1="0" x2="1" y2=".4"><stop offset="0" stop-color="#5b6774"/><stop offset=".35" stop-color="#d5dde5"/><stop offset=".6" stop-color="#8894a1"/><stop offset="1" stop-color="#39434d"/></linearGradient>
 <linearGradient id="t" y2="1" x2="0"><stop offset="0" stop-color="#000" stop-opacity=".95"/><stop offset=".22" stop-color="#000" stop-opacity="0"/><stop offset=".78" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".95"/></linearGradient>
 <radialGradient id="g"><stop offset="0" stop-color="#35e0c2" stop-opacity=".5"/><stop offset="1" stop-color="#35e0c2" stop-opacity="0"/></radialGradient>
 <clipPath id="c"><path d="M120 0C190 150 215 300 215 450S190 750 120 900H400C470 750 500 600 500 450S470 150 400 0Z"/></clipPath>
</defs>
<g clip-path="url(#c)">
 <rect width="${W}" height="${H}" fill="url(#f)"/><g transform="translate(150 0) skewX(0)">${knit}</g>
 <rect width="${W}" height="${H}" fill="url(#t)"/>
</g>
<ellipse cx="357" cy="450" rx="190" ry="150" fill="url(#g)"/>
<rect x="228" y="345" width="258" height="210" rx="46" fill="#06080a"/>
<rect x="234" y="350" width="246" height="198" rx="42" fill="url(#b)"/>
<rect x="246" y="362" width="222" height="174" rx="33" fill="#10151a"/>
<path d="M279 362H435Q468 362 468 395V420Q360 400 246 470V395Q246 362 279 362Z" fill="#fff" opacity=".07"/>
<path d="M286 452h34l14-34 24 66 20-46 10 14h40" fill="none" stroke="#35e0c2" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>
</svg>`;
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: W, height: H } });
  await p.setContent(`<body style="margin:0">${svg}</body>`);
  await p.screenshot({ path: out, omitBackground: true });
  await b.close();
})();
