// node batch.js outdir spec1.json spec2.json ... -> outdir/<asset>_<variant>_<id>.jpg (hero 640x640), one browser
const {chromium}=require('playwright');const fs=require('fs');const path=require('path');
(async()=>{const [out,...specs]=process.argv.slice(2);fs.mkdirSync(out,{recursive:true});
const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
for(const f of specs){const p=await b.newPage({viewport:{width:640,height:640}});await p.goto('file://'+path.join(__dirname,'render.html'));
const s=JSON.parse(fs.readFileSync(f,'utf8'));const parts=f.split('/');const name=parts.at(-3)+'_'+parts.at(-2)+'_'+s.id+'.jpg';
await p.evaluate(s=>renderSpec(s,640,640,true),s);await p.screenshot({path:path.join(out,name),type:'jpeg',quality:82});await p.close();}
await b.close();console.log('done',specs.length)})().catch(e=>{console.error(e);process.exit(1)});
