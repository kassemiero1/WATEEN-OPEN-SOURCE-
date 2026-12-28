// Previews AgeOrb.swift's motion: node Tools/intro-art/orb.js out.png   (idle, then a finger from 4 s to 6 s, then let go)
const fs = require('fs'), path = require('path'), { chromium } = require('playwright')
const src = fs.readFileSync(path.join(__dirname, '../../Wateen/Features/Healthspan/AgeOrb.swift'), 'utf8')
const F = 'n|px|py|vx|vy|home|pull|lit|wobble|touching|fx|fy|fvx|fvy'
const body = src.split('// FIELD')[1].split('// END')[0]
  .replace(/func (\w+)\(([^)]*)\)(?: -> \w+)? \{/g, (_, n, a) => `F.${n} = (${a.replace(/_ (\w+): \w+/g, '$1')}) => {`)
  .replace(/(let|var) (\w+): Double/g, 'let $2').replace(/for i in 0\.\.<n \{/g, 'for (let i = 0; i < F.n; i++) {').replace(/if ([^{\n]+) \{/g, 'if ($1) {')
  .replace(new RegExp(`(?<![\\w.])(${F.replace('n|', '')})(?![\\w:])`, 'g'), 'F.$1').replace(/(?<![\w.])edge\(/g, 'F.edge(')
const html = `<canvas id=c></canvas><script>
const {sin,cos,max,min,pow,sqrt,atan2,floor,abs}=Math,rnd=i=>{const x=sin(i*12.9898+4.1)*43758.5453;return x-floor(x)},ease=x=>{const u=min(1,max(0,x));return u*u*(3-2*u)},pick=(c,x,y)=>c?x:y
const F={n:190,px:[],py:[],vx:[],vy:[],home:[],pull:[],lit:[],wobble:0,touching:false,fx:0,fy:0,fvx:0,fvy:0}
for(let i=0;i<F.n;i++){const g=rnd(i)*6.28319;F.home.push(rnd(i+900)<.2?.45+.4*rnd(i+300):.97-.27*rnd(i+300)*rnd(i+500));F.pull.push(rnd(i+700)<.35?.25+.6*rnd(i+800):0);const r=.15+.5*rnd(i+100);F.px.push(sin(g)*r);F.py.push(-cos(g)*r);F.vx.push(0);F.vy.push(0);F.lit.push(0)}
${body}
const looks={older:[0xB8701F,0xE0AE34,0x74420F,0x8E6F1D,0xEDBB62,0xFFE07A],younger:[0x1FA86C,0x35E69A,0x0C5638,0x178055,0x4FE3A0,0x8CFFC9],onTrack:[0x4A8FCB,0x3FD0BC,0x224E78,0x1F7A6E,0x86C6FF,0x7DF0DC],locked:[0xB53BE0,0xD85BFF,0x4C1766,0x6A2488,0xD98CFF,0xF0B4FF],hidden:[0x74787E,0xA9ADB3,0x3A3D42,0x484C51,0xC4C8CD,0xE8EAEC]}
const S=400,N=5,cv=document.getElementById('c'),g=cv.getContext('2d'),rgb=(h,o=1)=>'rgba('+(h>>16)+','+(h>>8&255)+','+(h&255)+','+o+')',mx=(a,b,k)=>[16,8,0].reduce((s,q)=>s+(Math.round((a>>q&255)+((b>>q&255)-(a>>q&255))*k)<<q),0)
cv.width=N*S;cv.height=4*S;g.fillStyle='#0b0d0f';g.fillRect(0,0,cv.width,cv.height)
function paint(k,look,t,label){const l=looks[look],R=S/2*.92;g.save();g.translate(k%N*S+S/2,floor(k/N)*S+S/2);const dn=(a,b)=>{const q=g.createLinearGradient(0,-R,0,R);q.addColorStop(0,rgb(a));q.addColorStop(1,rgb(b));return q};g.beginPath();for(let i=0;i<144;i++){const a=i/144*6.28319,r=F.edge(a,t)*R;g.lineTo(sin(a)*r,-cos(a)*r)}g.closePath();g.fillStyle=dn(l[2],l[3]);g.fill();const q=g.createRadialGradient(0,0,0,0,0,R);[[0,1],[.44,1],[.6,.86],[.82,.36],[1,0]].forEach(([a,o])=>q.addColorStop(a,'rgba(0,0,0,'+o+')'));g.fillStyle=q;g.fill();const edge=new Path2D();for(let i=0;i<=144;i++){const a=i/144*6.28319,r=F.edge(a,t)*R;edge.lineTo(sin(a)*r,-cos(a)*r)}
for(let i=0;i<F.n;i++){const z=rnd(i+600),soft=i%9==0,r=(soft?2.6+2.6*z:.55+2.7*z*z*z)*(1+1.1*F.lit[i])*R/170;g.beginPath();g.arc(F.px[i]*R,F.py[i]*R,r,0,7);g.fillStyle=rgb(mx(l[4],l[5],min(1,max(0,(F.py[i]+1)/2))),soft?.3+.25*F.lit[i]:.65+.35*F.lit[i]);g.fill()}
g.strokeStyle=dn(l[0],l[1]);g.lineWidth=1.9;g.stroke(edge);g.fillStyle='#fff';g.font='14px sans-serif';g.fillText(label,-R,-R+6);g.restore()}
let t=0,k=0;const shots=[.1,.6,1.2,2,3.2,4,4.3,4.6,5,5.4,5.8,6.1,6.6,7.4,9]
const most=p=>.008+.085*pow((p+1)/4,1.6)
while(k<shots.length){t+=1/60;F.wobble+=(most(1.1)*ease((t-.6)/2.4)-F.wobble)/30;F.touching=t>4&&t<6;if(F.touching){const x=-.3+.5*sin((t-4)*2),y=-.2+.35*sin((t-4)*3);F.fvx=(x-F.fx)*40;F.fvy=(y-F.fy)*40;F.fx=x;F.fy=y}F.step(1/60,t);if(t>=shots[k]){paint(k,'older',t,shots[k]+' s'+(F.touching?' touched':''));k++}}
;[['younger',.6],['onTrack',1],['locked',1],['hidden',-1],['hidden',3]].forEach(([l,p])=>{F.wobble=most(p);paint(k++,l,t,l+' pace '+p)})
</script>`
;(async () => { const b = await chromium.launch(), p = await b.newPage(); p.on('pageerror', e => console.log('page error:', e.message)); await p.setContent(html); await (await p.$('canvas')).screenshot({ path: process.argv[2] }); await b.close() })()
