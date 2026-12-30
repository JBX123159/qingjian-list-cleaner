// Verify actual offline downloads and re-uploads at both entry points.
const {chromium}=require('playwright');
const {execFileSync}=require('node:child_process');
const assert=require('node:assert/strict'), fs=require('node:fs');
const path=require('node:path'), {pathToFileURL}=require('node:url');
const root=path.resolve(__dirname,'..');
const exe=path.join(root,'_build/native/release/build/cmd/main/main.exe');
const temp=fs.mkdtempSync(path.join(require('node:os').tmpdir(),'qj-check-'));
const local=(...names)=>path.join(temp,...names);

async function exercise(browser,entry,i){
  const page=await browser.newPage({offline:true,acceptDownloads:true,viewport:{width:390,height:844}});
  const errors=[];
  page.on('request',r=>{if(!/^(file|blob):/.test(r.url())) errors.push(r.url())});
  page.on('pageerror',e=>errors.push(String(e)));
  page.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
  await page.goto(pathToFileURL(path.join(root,entry)).href);
  const pick=(key,file)=>page.setInputFiles('#'+key,file);
  const click=key=>page.click('#'+key);
  await click('pairTab');
  await pick('before',local('a.csv'));
  await pick('after',local('b.csv'));
  const out=local('download'+i);
  fs.mkdirSync(out);
  for(const id of ['changes','origins','binding']){
    const [dl]=await Promise.all([page.waitForEvent('download'),click(id)]);
    const file=id+(id==='binding'?'.txt':'.csv');
    assert.equal(dl.suggestedFilename(),file);
    const dest=path.join(out,file);
    await dl.saveAs(dest);
    assert.deepEqual(fs.readFileSync(dest),fs.readFileSync(local('cli',file)));
  }
  execFileSync(exe,['verify-bound',local('a.csv'),local('b.csv'),out,local('cli','binding.txt')]);
  await page.click('#proof summary');
  await pick('checkChanges',path.join(out,'changes.csv'));
  await pick('checkOrigins',path.join(out,'origins.csv'));
  await pick('trusted',local('cli','binding.txt'));
  async function verify(kind){
    await click('verifyBound');
    await page.waitForSelector('#proofMsg.'+kind,{timeout:5000});
  }
  await verify('ok');
  assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
  await pick('after',local('c.csv'));
  assert.equal(await page.locator('#proofMsg.ok').count(),0);
  await verify('bad');
  assert.match(await page.textContent('#proofMsg'),/可信清单/);
  await pick('after',local('b.csv'));
  await pick('checkChanges',local('cli','origins.csv'));
  await verify('bad');
  await pick('checkChanges',local('cli','changes.csv'));
  await pick('trusted',{name:'binding.txt',mimeType:'text/plain',buffer:Buffer.from([255])});
  await verify('bad');
  await pick('trusted',path.join(out,'binding.txt'));
  await verify('ok');
  await click('pairClear');
  for(const id of ['binding','verifyBound'])assert(await page.isDisabled('#'+id));
  assert.equal(await page.locator('#proofMsg.ok').count(),0);
  assert(await page.evaluate(()=>JSON.parse(window.bindQingjian('id,name,email\n1,A,a@x.invalid\uD800','id,name,email\n1,A,a@x.invalid')).manifest===''));
  assert.deepEqual(errors,[]);
  await page.close();
  console.log('PASS',entry,'3 downloads match CLI, re-upload OK, substitution/report/encoding rejected, clear, 390px, zero remote requests/errors');
}

(async()=>{
  const start='id,name,email,note\r\n001,甲,a@e.invalid,';
  for(const [key,value] of [['a','old'],['b','😀é'],['c','😀e\u0301']])
    fs.writeFileSync(local(key+'.csv'),(key==='a'?'\ufeff':'')+start+value);
  execFileSync(exe,['bind-diff',local('a.csv'),local('b.csv'),local('cli')]);
  const browser=await chromium.launch({executablePath:process.env.CHROMIUM});
  try {
    await exercise(browser,'index.html',0);
    await exercise(browser,'dist/Qingjian.html',1);
  } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
  .finally(()=>fs.rmSync(temp,{recursive:true,force:true}));
