// usage: node tools/cars/render.js outdir spec1.json [spec2.json ...]
//   -> outdir/<id>.png : 3 views (front 3/4, side, rear 3/4), 1500x520. One browser for all specs.
const {chromium}=require('playwright');const fs=require('fs');const path=require('path');
(async()=>{const [out,...specs]=process.argv.slice(2);fs.mkdirSync(out,{recursive:true});
const html='file://'+path.resolve(__dirname,'../../concept-art/tools/render.html');
const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
for(const f of specs){const p=await b.newPage({viewport:{width:1500,height:520}});await p.goto(html);
const s=JSON.parse(fs.readFileSync(f,'utf8'));await p.evaluate(s=>renderSpec(s,1500,520,false),s);
const o=path.join(out,s.id+'.png');await p.screenshot({path:o});await p.close();console.log('ok',o,s.parts.length,'parts');}
await b.close();})().catch(e=>{console.error(e);process.exit(1)});
