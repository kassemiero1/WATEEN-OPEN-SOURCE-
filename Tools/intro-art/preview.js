// Previews IntroScenes.swift without a Mac: turns the scenes into JavaScript and draws a contact sheet.
// node Tools/intro-art/preview.js out.png [seconds] [id,id...]
const fs = require('fs'), path = require('path'), { chromium } = require('playwright')
const src = fs.readFileSync(path.join(__dirname, '../../Wateen/Features/Intro/IntroScenes.swift'), 'utf8')
let js = src.split('// SCENES')[1].split('// END')[0]
  .replace(/static func (\w+)\(([^)]*)\)(?: -> \w+)? \{/g, (_, n, a) => `function ${n}(${a.replace(/_ (\w+): \w+/g, '$1')}) {`)
  .replace(/for (\w+) in 0\.\.<([^{]+) \{/g, 'for (let $1 = 0; $1 < $2; $1++) {')
  .replace(/if ([^{\n]+) \{/g, 'if ($1) {')
  .replace(/function road\(([^)]*)\) \{ ([^}]+) \}/g, 'function road($1) { return $2 }')
  .replace(/let (\w+): \w+ =/g, 'let $1 =')
  .replace(/i \/ 2\)/g, 'Math.floor(i / 2))')
const colors = { sp: [0x6F8BFF, 0xFFC45A], j: [0xA06BFF, 0xFF7BD0], st: [0x7D8CFF, 0x4AD6FF], sm: [0x35C8E0, 0x7FF0D0], co: [0x8A6BFF, 0x3FA9FF], cm: [0xA06BFF, 0x3FA9FF], hc: [0xFF6FA3, 0xFFC45A], sv: [0x4AA8FF, 0x19EC8A], lb: [0x2FE0A0, 0x4AA8FF], nu: [0xFF9250, 0xFFC45A], ra: [0xF0A94A, 0xFFD98A], im: [0x7D8CFF, 0x19EC8A], wa: [0xC23BE0, 0xFF8FA0] }
const page = `<canvas id=c></canvas><script>
const TAU=Math.PI*2,{sin,cos,abs,min,max,floor,pow,exp}=Math,Double=x=>+x,Int=Math.floor,W=0xFFFFFF,K=0x0B0E11,GREEN=0x19EC8A,YELLOW=0xFFDE4A,RED=0xFF4B5C,BLUE=0x4AA8FF,GOLD=0xFFC45A
const frac=x=>x-floor(x),rnd=i=>frac(sin(i*12.9898+4.1)*43758.5453),mix=(x,y,k)=>x+(y-x)*k,unit=x=>min(1,max(0,x)),ease=x=>{const u=unit(x);return u*u*(3-2*u)},pulse=(k,w)=>{const d=min(frac(k),1-frac(k));return ease(1-d/w)},pick=(c,x,y)=>c?x:y,pick2=pick
const rgba=(c,o)=>'rgba('+(c>>16)+','+(c>>8&255)+','+(c&255)+','+unit(o)+')',lighter=(c,k)=>{const f=v=>Math.round(v+(255-v)*k);return f(c>>16)*65536+f(c>>8&255)*256+f(c&255)},darker=(c,k)=>{const f=v=>Math.round(v*(1-k));return f(c>>16)*65536+f(c>>8&255)*256+f(c&255)}
class Pen{constructor(g){this.g=g;this.pts=[]}
to(x,y){this.pts.push([x,y])}
path(close){const g=this.g;g.beginPath();this.pts.forEach((q,i)=>i?g.lineTo(...q):g.moveTo(...q));if(close)g.closePath();this.pts=[]}
stroke(w,c,o){const g=this.g;this.path();g.lineWidth=w;g.lineCap=g.lineJoin='round';g.strokeStyle=rgba(c,o);g.stroke()}
fill(c,o){this.path(1);this.g.fillStyle=rgba(c,o);this.g.fill()}
fade(c,o,y0,y1){this.path(1);const l=this.g.createLinearGradient(0,y0,0,y1);l.addColorStop(0,rgba(c,o));l.addColorStop(1,rgba(c,0));this.g.fillStyle=l;this.g.fill()}
dot(x,y,r,c,o){if(r<=0)return;const g=this.g;g.beginPath();g.arc(x,y,r,0,TAU);g.fillStyle=rgba(c,o);g.fill()}
rad(x,y,r,stops,fx=0,fy=0){const g=this.g,q=g.createRadialGradient(x+fx,y+fy,0,x,y,r);stops.forEach(([k,c,o])=>q.addColorStop(k,rgba(c,o)));g.beginPath();g.arc(x,y,r,0,TAU);g.fillStyle=q;g.fill()}
glow(x,y,r,c,o){if(o>0)this.rad(x,y,r,[[0,c,o*.75],[.35,c,o*.36],[.7,c,o*.08],[1,c,0]])}
arc(x,y,r,w,c,o,a,b){if(b<=a)return;const g=this.g;g.beginPath();g.arc(x,y,r,a*TAU-TAU/4,b*TAU-TAU/4);g.lineWidth=w;g.lineCap='round';g.strokeStyle=rgba(c,o);g.stroke()}
ring(x,y,r,w,c,o,a,b){this.arc(x,y,r,w,c,o,a,b)}
line(x0,y0,x1,y1,w,c,o){this.to(x0,y0);this.to(x1,y1);this.stroke(w,c,o)}
rr(x,y,w,h,r){this.g.beginPath();this.g.roundRect(x-w/2,y-h/2,w,h,min(r,w/2,h/2))}
bar(x,y,w,h,r,c,o){this.rr(x,y,w,h,r);this.g.fillStyle=rgba(c,o);this.g.fill()}
lin(y0,y1,a,b){const l=this.g.createLinearGradient(0,y0,0,y1);l.addColorStop(0,a);l.addColorStop(1,b);return l}
beam(x,y,w,h,r,c,o){this.glow(x,y-h/2+r,w*1.7,c,o*.5);this.rr(x,y,w,h,r);this.g.fillStyle=this.lin(y-h/2,y+h/2,rgba(lighter(c,.35),o),rgba(darker(c,.35),o*.75));this.g.fill()}
glass(x,y,w,h,r,c,o){const g=this.g;this.rr(x,y,w,h,r);g.fillStyle=rgba(0x15191D,o*.72);g.fill();g.fillStyle=this.lin(y-h/2,y+h/2,rgba(lighter(c,.3),o*.42),rgba(c,o*.1));g.fill();g.lineWidth=1.5;g.strokeStyle=this.lin(y-h/2,y+h/2,rgba(W,o*.6),rgba(c,o*.25));g.stroke()}
disc(x,y,r,c,o){const g=this.g;this.rad(x,y,r,[[0,0x0B0E11,.9],[.55,0x0B0E11,.88],[1,darker(c,.35),.25+.6*o]]);g.beginPath();g.arc(x,y,r,0,TAU);g.lineWidth=1.8;g.strokeStyle=rgba(lighter(c,.2),.25+.7*o);g.stroke()}
ball(x,y,r,c,o){this.rad(x,y,r,[[0,lighter(c,.55),o],[.45,c,o],[1,darker(c,.45),o]],-r*.32,-r*.38)}
bubble(x,y,r,c,o){this.dot(x,y,r,c,o*.25);this.ring(x,y,r,1.4,lighter(c,.5),o*.9,0,1);this.dot(x-r*.35,y-r*.35,r*.18,W,o)}
petal(x,y,r,c,o){const g=this.g;this.rad(x,y,r,[[0,c,o*.25],[.7,c,o*.55],[1,lighter(c,.2),o]]);g.beginPath();g.arc(x,y,r,0,TAU);g.lineWidth=1.5;g.strokeStyle=rgba(lighter(c,.5),min(1,o*1.6));g.stroke()}
knob(x,y,r,c){this.glow(x,y,r*2.6,c,.7);this.dot(x,y,r,W,1);this.dot(x,y,r*.5,c,1)}
slabAt(x,y,s,k,u,v){return[x+(u*.95+v*.32)*s,y+(v*k-u*.13)*s]}
slab(x,y,s,k,c,o){const q=[[-1,-1],[1,-1],[1,1],[-1,1]].map(([u,v])=>this.slabAt(x,y,s,k,u,v));const g=this.g;for(const d of[7,0]){q.forEach(z=>this.to(z[0],z[1]+d));this.fill(d?0x2A2F34:darker(c,.55),d?.95:.96)}q.forEach(z=>this.to(...z));this.pts.push(q[0]);this.stroke(1.5,c,min(1,o*2))}
slabLine(x,y,s,k,v,u0,u1,w,c,o){const a=this.slabAt(x,y,s,k,u0,v),b=this.slabAt(x,y,s,k,u1,v);this.line(...a,...b,w,c,o)}
band(x,y,s,c){const g=this.g;g.save();g.translate(x,y);g.scale(s,s)
const l=g.createLinearGradient(0,-165,0,165);l.addColorStop(0,rgba(c,0));l.addColorStop(.32,rgba(darker(c,.45),1));l.addColorStop(.68,rgba(darker(c,.45),1));l.addColorStop(1,rgba(c,0));this.rr(0,0,84,330,6);g.fillStyle=l;g.fill()
for(let i=0;i<33;i++){const q=-160+i*10,k=1-abs(q)/165;this.line(-37,q,37,q,1.6,W,.13*k)}
this.rr(0,0,96,118,24);g.fillStyle=this.lin(-59,59,rgba(0x3A4148,1),rgba(0x0E1114,1));g.fill();g.lineWidth=2;g.strokeStyle=this.lin(-59,59,rgba(W,.75),rgba(c,.35));g.stroke()
this.bar(0,-49,58,3,1.5,W,.35);this.bar(0,50,30,3,1.5,c,.9);g.restore()}
}
${js}
const ids=IDS,cols=COLS,T=TIME,N=8,S=250,cv=document.getElementById('c'),g=cv.getContext('2d')
cv.width=N*S;cv.height=Math.ceil(ids.length/N)*(S+18);g.fillStyle='#14191c';g.fillRect(0,0,cv.width,cv.height)
ids.forEach((id,i)=>{g.save();g.beginPath();g.rect(i%N*S,Math.floor(i/N)*(S+18),S,S+18);g.clip();g.fillStyle='#fff';g.fillText(id,i%N*S+6,Math.floor(i/N)*(S+18)+S+12);g.translate(i%N*S+S/2,Math.floor(i/N)*(S+18)+S/2);g.scale(S/350,S/350);const c=cols[id.replace(/\\d/g,'')];try{eval(id)(new Pen(g),T,1,c[0],c[1])}catch(e){document.title+=id+': '+e.message+'; '}g.restore()})
</script>`
const all = [...src.matchAll(/"(\w+)": \1\b/g)].map(m => m[1])
const ids = process.argv[4] ? process.argv[4].split(',') : all
;(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 2000, height: 1900 } })
  p.on('pageerror', e => console.log('page error:', e.message))
  await p.setContent(page.replace('IDS', JSON.stringify(ids)).replace('COLS', JSON.stringify(colors)).replace('TIME', process.argv[3] || '2.6'))
  console.log(ids.length, 'scenes', await p.title()); await (await p.$('canvas')).screenshot({ path: process.argv[2] }); await b.close()
})()
