// Pictures for the Read more articles. (The introductions draw themselves now: IntroScenes.swift, preview.js.)
// Only pictures an article names are kept; delete the rest after a run.
// Draws scenes.js into Assets.xcassets/IntroArt (JPEG) with the container's Chromium.
// node render.js [outDir]   A little grain is added so dark gradients don't band.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const { names, svg, W, H } = require('./scenes.js');
const out = process.argv[2] || path.join(__dirname, '../../Wateen/Resources/Assets.xcassets/IntroArt');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: W, height: H } });
  fs.mkdirSync(out, { recursive: true });
  fs.writeFileSync(path.join(out, 'Contents.json'), JSON.stringify({ info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
  for (const n of names) {
    await p.setContent(`<style>body{margin:0;background:#000}svg{display:block}i{position:fixed;inset:0;opacity:.05}</style>${svg(n)}<i><svg width="${W}" height="${H}"><filter id="n"><feTurbulence type="fractalNoise" baseFrequency=".8" numOctaves="1" seed="4"/><feColorMatrix type="saturate" values="0"/></filter><rect width="100%" height="100%" filter="url(#n)"/></svg></i>`);
    const dir = path.join(out, `art-${n}.imageset`); fs.mkdirSync(dir, { recursive: true });
    await p.screenshot({ path: path.join(dir, `art-${n}.jpg`), type: 'jpeg', quality: 80 });
    fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({ images: [{ filename: `art-${n}.jpg`, idiom: 'universal' }], info: { author: 'xcode', version: 1 } }, null, 2) + '\n');
  }
  await b.close(); console.log(names.length, 'images');
})();
