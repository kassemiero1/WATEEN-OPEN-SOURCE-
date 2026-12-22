// Draws badges.js into Assets.xcassets/BadgeArt (transparent PNG) with the container's Chromium.
// node render.js [outDir]            node render.js --sheet out.png   (every medal on one page, to look at)
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const B = require('./badges.js'), PX = 540;
const uri = s => 'data:image/svg+xml;base64,' + Buffer.from(s).toString('base64');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: PX, height: PX } });
  if (process.argv[2] === '--sheet') {
    await p.setViewportSize({ width: 1600, height: 1200 });
    const cell = (n, m) => `<div style="position:relative;width:200px;height:200px;display:inline-block">${[B.frame(B.shapeOf(n), m), B.scene(n)].map(s => `<img src="${uri(s)}" style="position:absolute;width:200px">`).join('')}</div>`;
    await p.setContent(`<body style="margin:0;background:#13161c;font-size:0">${B.scenes.map((n, i) => cell(n, B.metals[i % 4])).join('')}`);
    await p.waitForTimeout(500); await p.screenshot({ path: process.argv[3] }); await b.close(); return;
  }
  const out = process.argv[2] || path.join(__dirname, '../../Wateen/Resources/Assets.xcassets/BadgeArt');
  const info = { author: 'xcode', version: 1 }, json = (f, o) => fs.writeFileSync(f, JSON.stringify(o, null, 2) + '\n');
  fs.mkdirSync(out, { recursive: true }); json(path.join(out, 'Contents.json'), { info });
  const save = async (name, svg) => {
    await p.setContent(`<style>body{margin:0}svg{display:block;width:${PX}px;height:${PX}px}</style>${svg}`);
    const dir = path.join(out, `${name}.imageset`); fs.mkdirSync(dir, { recursive: true });
    await p.screenshot({ path: path.join(dir, `${name}.png`), omitBackground: true });
    json(path.join(dir, 'Contents.json'), { images: [{ filename: `${name}.png`, idiom: 'universal' }], info, properties: { 'compression-type': 'lossy' } });
  };
  for (const n of B.scenes) await save(`badge-${n}`, B.scene(n));
  for (const k of B.shapes) for (const m of B.metals) await save(`medal-${k}-${m}`, B.frame(k, m));
  await b.close(); console.log(B.scenes.length, 'scenes,', B.shapes.length * B.metals.length, 'frames');
})();
