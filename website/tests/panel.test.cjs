const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require.resolve('../panel/panel.js'), 'utf8');
const tick = () => new Promise(resolve=>setImmediate(resolve));

async function panel() {
  let now=0, seq=0;
  const timers=new Map(), listeners={}, elements={};
  const node=()=>({hidden:false,value:'',textContent:'',children:[],
    reset(){},close(){this.open=false},showModal(){this.open=true},
    append(...args){this.children.push(...args)},replaceChildren(...args){this.children=args},
    addEventListener(name,fn){listeners[name]=fn}});
  const get=id=>elements[id]??=node();
  get('filter').value='all';
  const data={remaining:61,users:[{email:'test@example.com',username:'alice',display:'Alice',sessions:'1'}],events:[],ops:0,size:15,total:1,found:1,sessions:1,blocked:0,page:0};
  const ok=()=>({status:200,ok:true,json:async()=>data});
  const globals=vm.createContext({
    AbortSignal, Date:class extends Date { static now(){return now} },
    document:Object.assign(node(),{getElementById:get,createElement:node}), window:node(),
    clearTimeout(id){timers.delete(id)},setTimeout(fn,ms){timers.set(++seq,{fn,ms});return seq},
    fetch:async()=>ok(),
  });
  vm.runInContext(source,globals);
  await tick();
  assert.equal(get('app').hidden,false);
  return {get,globals,timers,listeners,ok,advance:ms=>now+=ms};
}
function closed({get,globals}) {
  assert.equal(get('app').hidden,true);
  assert.equal(get('gate').hidden,false);
  assert.equal(get('users').children.length,0);
  assert.equal(vm.runInContext('accounts.length',globals),0);
}
test('TTL clears private rows locally and ignores late success',async()=>{
  const p=await panel();
  let resolve;
  p.globals.fetch=()=>new Promise(done=>resolve=done);
  const pending=p.get('refresh').onclick();
  p.advance(60000);
  Array.from(p.timers.values())[0].fn();
  closed(p);
  resolve(p.ok());await pending;
  closed(p);
});
test('resume checks deadline before another network response',async()=>{
  const p=await panel();
  p.globals.fetch=async()=>{throw TypeError('offline')};
  p.advance(60001);
  p.listeners.visibilitychange();
  closed(p);
});
for(const status of [0,503]) test('local logout despite '+status,async()=>{
  const p=await panel();
  p.globals.fetch=async()=>{if(!status)throw TypeError('offline');return {status,ok:false}};
  await p.get('logout').onclick();
  closed(p);
  assert.match(p.get('loginError').textContent,/не подтвердил/);
});
test('page requests include filters, late page replies cannot overwrite new results',async()=>{
  const p=await panel();
  const calls=[];
  p.globals.fetch=async(_,options)=>{
    const payload=JSON.parse(options.body);
    calls.push(payload);
    return {status:200,ok:true,json:async()=>({...await p.ok().json(),page:payload.page,total:45,found:36})};
  };
  p.get('query').value='@alice';
  p.get('filter').value='live';
  await p.get('next').onclick();
  assert.deepEqual(calls[0],{action:'list',page:1,query:'@alice',filter:'live'});
  assert.equal(p.get('page').textContent,'2 / 3');
  assert.equal(p.get('found').textContent,'36 из 45');
  let finish;
  p.globals.fetch=()=>new Promise(done=>finish=done);
  const old=p.get('next').onclick();
  p.globals.fetch=async()=>p.ok();
  await p.get('prev').onclick();
  finish({status:200,ok:true,json:async()=>({...await p.ok().json(),page:2,total:45,found:36})});
  await old;
  assert.equal(p.get('page').textContent,'1 / 1');
});
