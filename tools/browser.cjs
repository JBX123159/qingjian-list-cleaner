// Exercise the real file picker, policy selector and two downloaded CSVs.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url'),{chromium}=require('playwright');
const cases=require('./cases.json');
const dest=path.resolve(process.argv[3]||'dist/evidence');
const entry=path.resolve(process.argv[2]||'index.html');
const conflict=fs.readFileSync(path.resolve(__dirname,'../examples/roster/conflicts.csv'),'utf8');
cases.push(['ids',conflict,[2,4,1]]);
const batch=Array.from({length:10000},(_,i)=>'同名,a@example.invalid,'+String(i%9000).padStart(6,'0'));
cases.push(['batch','姓名,邮箱,编号\n'+batch.join('\n'),[9000,0,1000]]);
(async()=>{
  fs.mkdirSync(dest,{recursive:true});
  const browser=await chromium.launch({executablePath:process.env.CHROMIUM});
  try{
    const page=await browser.newPage({offline:true,viewport:{width:1170,height:820},acceptDownloads:true});
    page.setDefaultTimeout(7000);
    const network=[],errors=[];
    page.on('request',r=>{if(!/^(file|blob):/.test(r.url()))network.push(r.url())});
    page.on('pageerror',e=>errors.push(String(e)));
    page.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
    await page.goto(pathToFileURL(entry).href);
    console.log('Chromium',browser.version(),path.basename(entry),'offline');
    const choose=async input=>{
      await page.setInputFiles('#f',{name:'synthetic.csv',mimeType:'text/csv',buffer:Buffer.from(input)});
      await page.waitForFunction(()=>document.getElementById('o').classList.contains('bad')||!document.getElementById('dl').disabled);
    };
    const counts=async()=>Promise.all(['ok','review','dup'].map(async id=>Number(await page.textContent('#'+id))));
    const download=async(id,file)=>{
      // Space real clicks so Chromium can finish consecutive downloads.
      await page.waitForTimeout(260);
      const [d]=await Promise.all([page.waitForEvent('download'),page.click('#'+id)]);
      await d.saveAs(path.join(dest,file));
    };
    await page.click('#demo');
    assert.deepEqual(await counts(),[3,1,1]);
    await page.screenshot({path:path.join(dest,'demo.png'),fullPage:true});
    await page.setViewportSize({width:390,height:844});
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    await page.screenshot({path:path.join(dest,'mobile.png'),fullPage:true});
    await page.setViewportSize({width:1170,height:820});
    await page.click('#clear');
    assert(await page.isDisabled('#ledger'));
    for(const [name,input,expected] of cases){
      await choose(input);
      assert(!await page.isVisible('#o.bad'),name+' '+await page.textContent('#o'));
      assert.equal(await page.locator('#body b').count(),0);
      if(name==='ids'){
        assert.deepEqual(await counts(),[5,0,2]);
        await page.check('#ids');
        assert.equal(await page.getByText('同号内容冲突',{exact:true}).count(),3);
        await page.screenshot({path:path.join(dest,'ids.png'),fullPage:true});
      }
      for(const policy of ['first','last']){
        await page.selectOption('#strategy',policy);
        assert.deepEqual(await counts(),expected,name);
        const n=expected.reduce((a,b)=>a+b);
        assert.equal(Number(await page.textContent('#total')),n);
        assert.equal(await page.locator('#body tr').count(),Math.min(100,n));
        for(const id of ['dl','ledger']) await download(id,name+'-'+policy+'-'+id+'.csv');
      }
      if(name==='ids'){
        await choose('name,email\nA,a@e.invalid');
        assert.match(await page.textContent('#o'),/需要编号列/);
        assert(await page.isDisabled('#dl') && await page.isDisabled('#ledger'));
        await page.uncheck('#ids');
        assert.deepEqual(await counts(),[1,0,0]);
      }
      console.log('PASS',name,expected.join('/'),'both policies, real CSV downloads');
    }
    for(const bad of ['','name,phone\n"abc','name,email,邮箱','姓名,编号','name,email\nx,y,z','name,phone\n"x"bad,123',Buffer.from([0xff,0xff]),Buffer.alloc(2097153,65),'name,email\n'+batch.concat('z').join('\n'),Array(65).fill('x').join(',')]){
      await choose(bad);
      assert(await page.isVisible('#o.bad'));
      assert(await page.isDisabled('#dl')&&await page.isDisabled('#ledger'));
      assert.equal(await page.locator('#body tr').count(),0);
    }
    await page.click('#demo');
    assert.deepEqual(await counts(),[3,1,1]);
    assert.deepEqual(network,[]);assert.deepEqual(errors,[]);
    console.log('PASS 10 invalid/limit cases, cleared stale results, recovery, 390px viewport, 0 remote requests and 0 page/console errors');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
