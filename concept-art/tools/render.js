// usage: node render.js spec.json out.png [W H]
const {chromium}=require('playwright');const fs=require('fs');const path=require('path');
(async()=>{const [spec,out,W='1500',H='520',mode='']=process.argv.slice(2);
const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});const p=await b.newPage({viewport:{width:+W,height:+H}});
await p.goto('file://'+path.join(__dirname,'render.html'));const s=JSON.parse(fs.readFileSync(spec,'utf8'));
await p.evaluate(([s,W,H,h])=>renderSpec(s,W,H,h),[s,+W,+H,mode==='hero']);await p.screenshot({path:out,type:out.endsWith('.jpg')?'jpeg':'png',quality:out.endsWith('.jpg')?82:undefined});await b.close();console.log('ok',out,s.parts.length+' parts');})().catch(e=>{console.error(e);process.exit(1)});
