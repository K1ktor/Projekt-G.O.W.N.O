// node tools/ui-preview/shot.js <out dir> <width>x<height>[:touch] <scenario...>   -> <out>/<scenario>_<size>.png + .issues.txt
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const [out, size, ...names] = process.argv.slice(2);
const [dim, touch] = size.split(':'), [w, h] = dim.split('x').map(Number);
const root = path.resolve(__dirname, '../..'), lune = process.env.LUNE || 'lune', fonts = process.env.UI_FONTS;
const face = (f, dir, w) => `@font-face{font-family:"${f}";font-weight:${w};src:url(data:font/woff2;base64,${fs.readFileSync(`${fonts}/${dir}/files/${dir}-latin-${w}-normal.woff2`).toString('base64')})}`;
const html = fs.readFileSync(path.join(__dirname, 'layout.html'), 'utf8')
  .replace('FONTFACES', [face('Luckiest Guy', 'luckiest-guy', 400), face('Fredoka One', 'fredoka-one', 400), face('Montserrat', 'montserrat', 400), face('Montserrat', 'montserrat', 700), face('Montserrat', 'montserrat', 900)].join(''))
  .replaceAll('ICONDIR', 'file://' + root + '/assets/icons');
(async () => {
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch();
  for (const n of names) {
    const json = path.resolve(out, `${n}.json`);
    process.stdout.write(`== ${n}\n` + execFileSync(lune, ['run', 'tools/ui-preview/run.luau', n, json, w, h, touch || 'mouse'], { cwd: root, encoding: 'utf8' }));
    const page = await b.newPage({ viewport: { width: w, height: h } });
    page.on('pageerror', e => console.log('page error', e.message));
    const file = path.resolve(out, '_page.html');
    fs.writeFileSync(file, html.replace('<script>', `<script>const D=${fs.readFileSync(json, 'utf8').replace(/</g, '\\u003c')};`));
    await page.goto('file://' + file);
    const issues = await page.evaluate(() => render());
    await page.waitForTimeout(150);
    await page.screenshot({ path: path.join(out, `${n}_${dim}.png`) });
    fs.writeFileSync(path.join(out, `${n}_${dim}.issues.txt`), issues.map(i => i.join(' | ')).join('\n'));
    fs.unlinkSync(json);
    await page.close();
  }
  await b.close();
})();
