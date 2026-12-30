// Usage: node tools/legacy.cjs path/to/original-index.html
const {chromium}=require('playwright'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
(async()=>{
 const browser=await chromium.launch({executablePath:process.env.CHROMIUM});
 try {
  const page=await browser.newPage({offline:true});
  for(const [name,input,expected,kept] of require('./cases.json')){
    if(kept===undefined)continue;
    await page.goto(pathToFileURL(process.argv[2]).href);
    await page.setInputFiles('#f',{name:'synthetic.csv',mimeType:'text/csv',buffer:Buffer.from(input)});
    await page.waitForSelector('#dl:enabled',{timeout:3000});
    const found=(await page.textContent('#o')).match(/清洗后 (\d+) 行（原 (\d+) 行）/);
    assert.deepEqual(found.slice(1).map(Number),[kept,expected.reduce((s,x)=>s+x)]);
    console.log('REPRODUCED',name,found[0]);
  }
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
