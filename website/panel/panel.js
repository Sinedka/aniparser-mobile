'use strict';
const $ = id => document.getElementById(id);
const labels = {delete:'Удаление аккаунта',edit:'Изменение профиля',block:'Блокировка',unblock:'Разблокировка',device:'Выход с устройства',revoke:'Завершение всех сеансов'};
let accounts = [], current, page = 0, generation = 0, expiry;
const yes = value => value === '1' || value === 'true';
const date = value => value && value !== '0' ? new Date(Number(value)*1000).toLocaleString('ru-RU',{dateStyle:'short',timeStyle:'short'}) : 'Нет данных';
function node(tag,text,style){
  const el=document.createElement(tag);
  el.textContent=text;
  if(style) el.className=style;
  return el;
}
function gate(){
  clearTimeout(expiry);
  generation++;
  $('detail').close();
  $('gate').hidden=false;
  $('app').hidden=$('logout').hidden=true;
  accounts=[];current=null;
  for(const name of ['users','audit','stats','service','devices','email','created','error']) $(name).replaceChildren();
  $('profile').reset();$('query').value='';$('password').value='';
}
async function request(action,data={}){
  const res=await fetch('/api/owner',{method:'POST',headers:{'Content-Type':'application/json','X-Ani-Panel':'1'},body:JSON.stringify({action,...data}),signal:AbortSignal.timeout(12000)});
  if(res.status===401){gate();throw Error(action==='login'?'Неверный ключ доступа.':'Войдите снова.')}
  if(!res.ok) throw Error(({403:'Проверьте ключ владельца.',400:'Проверьте поля профиля.',409:'Имя пользователя занято.',412:'Профиль изменён. Обновите список.',429:'Слишком много запросов. Повторите позже.'})[res.status]||'Сервис недоступен. Повторите позже.');
  return res.json();
}
function run(fn){
 return async event=>{
  event?.preventDefault();
  const button=event?.submitter||event?.currentTarget;
  if(button)button.disabled=true;
  for(const id of ['loginError','error','detailError']) $(id).textContent='';
  try{await fn()}catch(err){
    const target=$('detail').open?'detailError':$('gate').hidden?'error':'loginError';
    $(target).textContent=err instanceof TypeError || err.name==='TimeoutError'?'Проверьте соединение и повторите попытку.':err.message;
  }finally{if(button)button.disabled=button.id==='destroy'&&!canErase()}
 };
}
function render(){
  const q=$('query').value.trim().toLowerCase().replace(/^@/,'');
  const results=accounts.filter(u=>[u.email,u.display,u.username].some(t=>t.toLowerCase().includes(q)) &&
    ({all:true,live:+u.sessions>0,blocked:yes(u.blocked),unverified:!yes(u.verified)})[$('filter').value]);
  const pages=Math.max(1,Math.ceil(results.length/15));
  page=Math.min(page,pages-1);
  $('found').textContent=results.length+' из '+accounts.length;
  $('users').replaceChildren();
  for(const user of results.slice(page*15,page*15+15)){
    const row=node('button','','user');
    const who=node('span',user.display||user.email);
    who.append(node('small',[user.username?'@'+user.username:'',user.display?user.email:''].filter(Boolean).join(' · ')||'Профиль не заполнен'));
    const seen=node('span','Сеансов: '+user.sessions);
    seen.append(node('small',date(user.seen)));
    const blocked=yes(user.blocked);
    row.append(who,seen,node('span',blocked?'Блокировка':'Разрешён',blocked?'danger':'ok'),node('span','›'));
    row.onclick=run(()=>openUser(user));
    $('users').append(row);
  }
  if(!results.length)$('users').append(node('p','Аккаунты не найдены'));
  $('prev').disabled=!page;$('next').disabled=page===pages-1;
  $('page').textContent=(page+1)+' / '+pages;
}
async function load(){
  const rev=++generation;
  const data=await request('list');
  if(rev!==generation)return;
  $('gate').hidden=true;$('app').hidden=$('logout').hidden=false;
  accounts=data.users;
  $('stats').replaceChildren();
  for(const [name,value] of [
    ['Всего аккаунтов',accounts.length],['Активные сеансы',accounts.reduce((n,u)=>n+Number(u.sessions),0)],
    ['Заблокировано',accounts.filter(u=>yes(u.blocked)).length],['Операции синхронизации',data.ops]]){
    const card=node('div',name);
    card.append(node('strong',value.toLocaleString('ru-RU')));
    $('stats').append(card);
  }
  $('service').replaceChildren(node('span','● Сервис работает','ok'),'   ·   Резервная копия: '+date(data.backup)+'   ·   Почта '+(data.smtp?'включена':'отключена'));
  $('audit').replaceChildren();
  for(const event of data.events){
    const line=node('div','','event');
    line.append(node('span',labels[event.action]+' · '+(event.email||'Аккаунт удалён')),node('small',date(event.at)));
    $('audit').append(line);
  }
  if(!data.events.length)$('audit').append(node('p','Здесь появятся действия владельца с аккаунтами.'));
  render();
  clearTimeout(expiry);
  expiry=setTimeout(run(load),Math.min(3600,data.remaining||3600)*1000+1000);
}
async function openUser(user){
  clearRemoval();
  current=user;
  $('email').textContent=user.email;
  $('created').textContent='Регистрация: '+new Date(user.created).toLocaleDateString('ru-RU')+' · '+(yes(user.verified)?'Почта подтверждена':'Почта не подтверждена');
  $('display').value=user.display;$('handle').value=user.username;
  $('photo').hidden=!yes(user.photo);$('removeAvatar').checked=false;
  $('block').textContent=yes(user.blocked)?'Разблокировать':'Заблокировать';
  $('block').className=yes(user.blocked)?'':'danger';
  $('devices').replaceChildren(node('p','Загрузка…'));
  $('revoke').hidden=true;
  $('detail').showModal();
  const devices=await request('devices',{target:user.id});
  if(user!==current)return;
  $('devices').replaceChildren();
  $('revoke').hidden=!devices.length;
  if(!devices.length)$('devices').append(node('p','Активных сеансов нет'));
  for(const d of devices){
    const line=node('div','','device'), device=node('span',d.name), end=node('button','Завершить','sub');
    end.onclick=run(()=>change('device',{device:d.id}));
    device.append(node('small',date(d.seen)));line.append(device,end);$('devices').append(line);
  }
}
async function change(action,data={}){
  const target=current.id;
  const note=action==='block'?' Все сеансы завершатся, библиотека сохранится.':'';
  if(!confirm(labels[action]+' для '+current.email+'.'+note+' Продолжить?'))return;
  await request(action,{target,...data});
  $('detail').close();await load();
}
$('signin').onsubmit=run(async()=>{
  const password=$('password').value;$('password').value='';
  await request('login',{password});await load();
});
$('profile').onsubmit=run(()=>change('edit',{username:$('handle').value,display:$('display').value,revision:+current.revision,removeAvatar:$('removeAvatar').checked}));
$('revoke').onclick=run(()=>change('revoke'));
$('block').onclick=run(()=>change(yes(current.blocked)?'unblock':'block'));
$('logout').onclick=run(async()=>{await request('logout');gate()});
$('close').onclick=()=>$('detail').close();
$('refresh').onclick=run(load);
$('query').oninput=$('filter').onchange=()=>{page=0;render()};
$('next').onclick=()=>{page++;render()};
$('prev').onclick=()=>{page--;render()};
window.addEventListener('pageshow',e=>{if(e.persisted){gate();run(load)()}});
load().catch(err=>{if(err.message!=='Войдите снова.')$('loginError').textContent='Не удалось подключиться к сервису.'});

function clearRemoval(){
  $('removal').open=false;
  $('erase').reset();
  $('destroy').disabled=true;
}
$('detail').addEventListener('close',clearRemoval);
$('removal').ontoggle=()=>{if(!$('removal').open)clearRemoval()};
function canErase(){
  return current && $('confirmEmail').value.trim().toLowerCase()===current.email.toLowerCase() && $('confirmKey').value.length>0;
}
$('erase').oninput=()=>{$('destroy').disabled=!canErase()};
$('erase').onsubmit=run(async()=>{
  if(!canErase())return;
  const {id:target,email}=current;
  if(!confirm('Навсегда удалить '+email+' и все облачные данные? Отменить это действие нельзя.'))return;
  const password=$('confirmKey').value;
  $('confirmKey').value='';
  $('destroy').disabled=true;
  try{
    await request('delete',{target,email,password});
    if(current?.id===target){$('detail').close();current=null}
    await load();
  }finally{$('destroy').disabled=!canErase()}
});
