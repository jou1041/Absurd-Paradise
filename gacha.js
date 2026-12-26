// 人生轉蛋機「一顆換一顆」：答一題小事放進去，用手指轉，換到某個朋友對同一題的回答。
// 由 index.html 的 gachaView 載入。資料庫在 sql/2026-12-26c-gacha-swap.sql，匿名和隔天才送達都由那邊把關。
const GwRoom=(()=>{
const CSS_=`.gwr{display:grid;gap:12px}.gwr>*{width:100%;max-width:none}.gwr *{box-sizing:border-box;min-width:0}.gwr p{margin:0}
.gwr>.gw-m{display:block;width:min(100%,330px);margin:auto;overflow:visible}.gw-k{cursor:grab;touch-action:none}.gw-o{cursor:pointer}.gw-m :focus{outline:none}.gw-m :focus-visible{outline:3px solid #4d78cf;outline-offset:3px}.gw-m.lock .gw-kn{opacity:.45}
.gw-a{margin:0;padding:16px;display:grid;gap:10px;border:2px solid #40382e;border-radius:18px;background:#fffdf7}.gw-a h2{margin:0;font-size:22px!important;line-height:1.45;text-wrap:balance}
.gw-c{display:flex;flex-wrap:wrap;gap:8px}.u2 .gw-c button{flex:1 1 auto;width:auto;min-height:48px;margin:0;padding:4px 14px;background:#fffaf0;border:2px solid #40382e;border-radius:24px;font-weight:700}
.gw-f{display:grid;grid-template-columns:1fr auto;gap:8px;margin:0}.gw-f input{width:100%;min-height:50px;margin:0;padding:10px 12px;font-size:16px;border:2px solid #40382e;border-radius:12px;background:#fff}.u2 .gw-f button{width:auto;min-height:50px;margin:0;padding:0 16px;background:#e8c66d;border:2px solid #40382e;border-radius:12px;font-weight:800}
.u2 button.gw-l{justify-self:center;width:auto;min-height:44px;margin:0;padding:4px 10px;background:none;border:0;text-decoration:underline;text-underline-offset:3px;font-weight:500;color:#5d5444}
.gw-i{padding:10px 14px;border:2px dashed #b9a98a;border-radius:14px;overflow-wrap:anywhere}.gw-i small{display:block;color:#6b5b48}
.gw-e{padding:0;margin:0;border:2px solid #40382e;border-radius:18px;background:#fffdf7;overflow:hidden;overflow-wrap:anywhere;animation:gwp .35s ease-out}.gw-e header{display:flex;justify-content:space-between;padding:10px 14px;border-bottom:2px solid #40382e;font-size:14px}.gw-e>:not(header){margin:12px 16px}.gw-e .gw-q{margin-bottom:-6px;color:#6b5b48}.gw-e h2{font-size:24px!important;line-height:1.4;text-wrap:balance}
.gw-t{display:grid;grid-template-columns:1fr 1fr;gap:8px}.u2 .gw-t button{width:100%;min-height:50px;margin:0;padding:4px;background:#fffaf0;border:2px solid #40382e;border-radius:14px;font-weight:700}.u2 .gw-t [aria-pressed=true]{background:#d3dfbd}
.gw-r{padding:12px 14px;border:2px solid #40382e;border-radius:14px;background:#fffdf7;display:grid;gap:6px;overflow-wrap:anywhere}.gw-r small{color:#6b5b48}.gw-r b{font-size:18px}.gw-r .gw-n{padding:2px 8px;margin-left:6px;border-radius:8px;background:#fff3c4;font-size:14px;font-weight:700}.gw-n0{text-align:center;color:#6b5b48}
.gw-fall{animation:gwf .55s ease-in}.gw-bob{animation:gwb 2.4s ease-in-out infinite}
@keyframes gwp{from{opacity:0;transform:translateY(14px)}}@keyframes gwb{50%{transform:translateY(-5px)}}@keyframes gwf{0%{transform:translateY(-70px)}60%{transform:none}78%{transform:translateY(-14px)}}
@media(prefers-reduced-motion:reduce){.gw-e,.gw-fall,.gw-bob{animation:none}}`;
{const s=document.createElement('style');s.textContent=CSS_;document.head.appendChild(s)}
const O='stroke="#40382e" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"',COL=['#f0c94a','#b0a3cc','#f2a7ad','#adc8a4','#9cc3c8'];

// 題目：低頭看一眼就答得出來的小事。資料庫只記第幾題，所以只能往後面加，不能刪掉或換順序。
const Q=[
['購物車裡放最久、一直沒買的是什麼？','一雙鞋','一張椅子','一本書'],
['手機裡最新的一張照片，拍了什麼？','吃的','截圖','停車的位置'],
['一直拖著沒做的小事是什麼？','回一則訊息','繳費','收桌子'],
['今天說最多次的一句話是什麼？','好','不好意思','等一下'],
['昨天睡前，最後在看什麼？','短影片','工作訊息','天花板'],
['冰箱裡放最久的是什麼？','醬料包','半顆洋蔥','不敢打開的那盒'],
['包包裡一直沒拿出來的是什麼？','發票','一把傘','乾掉的濕紙巾'],
['最近重複聽最多次的是哪一首歌？','便利商店放的那首','同一張專輯','我沒有在聽歌'],
['現在手機剩多少電？','快沒了','一半','剛充飽'],
['最近一次笑出來，是因為什麼？','一支影片','朋友講的話','自己很蠢'],
['現在離你最近的飲料是什麼？','水','咖啡','昨天那杯'],
['今天最想逃走的是什麼時候？','起床','開會','現在'],
['最常假裝自己有在做的事是什麼？','聽對方說話','運動','存錢'],
['上次自己一個人吃飯，吃了什麼？','便利商店','麵','忘記了'],
['桌上跟工作最無關的東西是什麼？','零食','護手霜','一隻公仔'],
['上次計畫取消以後，你在做什麼？','躺著','滑手機','還是在工作'],
['最近捨不得丟的是什麼？','紙袋','舊衣服','一張票'],
['今天第一個跟你說話的人，說了什麼？','早安','借過','還沒有人'],
['下載了卻幾乎沒打開的 App 是什麼？','記帳','學英文','運動'],
['最近說過的一個小謊是什麼？','我快到了','我沒事','剛剛才看到訊息'],
['最近花得最值得的一百塊，買了什麼？','飲料','雞排','停車'],
['今天哪一刻覺得還不錯？','下班','第一口咖啡','還沒有'],
['睡不著的時候，都在想什麼？','明天的事','很久以前的事','宵夜'],
['最近默默做了、沒有人發現的事是什麼？','倒垃圾','換洗髮精','加班']];
const qText=i=>Q[i]?.[0]||'';

const cap=(x,y,r,c)=>`<circle cx="${x}" cy="${y}" r="${r}" fill="#fffaf0"/><path d="M${x-r} ${y}A${r} ${r} 0 0 1 ${x+r} ${y}Z" fill="${c}"/><circle cx="${x}" cy="${y}" r="${r}" fill="none" ${O}/><path d="M${x-r} ${y}H${x+r}" ${O}/>`;
const el=(html)=>{const d=document.createElement('div');d.innerHTML=html;return d.firstElementChild};
const btn_=(t,cls,f)=>{const b=document.createElement('button');b.className=cls;b.textContent=t;b.addEventListener('click',f);return b};

// ---------- 機器：把手用手指轉一圈，蛋會滾；點一下把手會自己轉 ----------
// draw()：轉滿一圈時去換蛋，回傳要掉出來的那顆（沒有就 null）；take(蛋)：點了出口的蛋；locked：還不能轉時，點把手說的話
let raf=0;
function machine({n,locked,draw,take}){
 cancelAnimationFrame(raf);const R=19,cols=['#b0a3cc','#e07a6a','#adc8a4','#f0c94a','#f2a7ad','#9cc3c8'];
 const B=Array.from({length:Math.max(1,n)},(_,i)=>{const x=45+(i%6)*44+(i%2)*5,y=75+(i/6|0)*36;return {x,y,px:x,py:y,a:i,c:cols[i%6]}});
 let live=n?B.slice():[];
 const svg=el(`<svg class="gw-m${locked?' lock':''}" viewBox="0 0 310 336" role="group" aria-label="人生轉蛋機">
 <path d="M4 48V152Q4 206 155 206T306 152V48Z" fill="#edf5f3" ${O}/><g class="gw-b"></g><path d="M24 62v66" stroke="#fff" stroke-width="7" stroke-linecap="round" opacity=".85"/>
 <path d="M4 48V16Q4 4 16 4H294Q306 4 306 16V48Z" fill="#2f3550" ${O}/><text x="155" y="33" text-anchor="middle" font-size="17" font-weight="900" letter-spacing="1.5" fill="#f0c94a">FRAGMENTS OF LIFE</text>
 <path d="M4 172Q30 206 155 206T306 172V314Q306 332 288 332H22Q4 332 4 314Z" fill="#e07a6a" ${O}/>
 <rect x="172" y="222" width="116" height="92" rx="12" fill="#40382e"/><g class="gw-o"></g>
 <g class="gw-k" role="button" tabindex="0" aria-label="轉動把手"><circle cx="90" cy="268" r="52" fill="#b85d50"/><g class="gw-kn"><circle cx="90" cy="268" r="45" fill="#f0c94a" ${O}/><rect x="77" y="229" width="26" height="78" rx="13" fill="#fffaf0" ${O}/><circle cx="90" cy="242" r="4" fill="#40382e"/></g></g></svg>`);
 const g=svg.querySelector('.gw-b'),kn=svg.querySelector('.gw-kn'),knob=svg.querySelector('.gw-k'),out=svg.querySelector('.gw-o');
 g.innerHTML=B.map(b=>`<g><circle r="17" fill="#fffaf0"/><path d="M-17 0A17 17 0 0 1 17 0Z" fill="${b.c}"/><circle r="17" fill="none" stroke="#40382e" stroke-width="3"/><path d="M-17 0H17" stroke="#40382e" stroke-width="2.5"/></g>`).join('');
 const dot=[...g.children];if(!n)dot[0].style.display='none';
 let ang=0,sum=0,busy=!!locked,drag=null,auto=0,started=false;
 const floor=x=>{const u=Math.min(1,Math.abs(x-155)/149);return 150+53*Math.sqrt(1-u*u)},kick=s=>live.forEach(b=>{b.px-=(Math.random()-.5)*s;b.py+=Math.random()*s*.9});
 function step(){if(started&&!svg.isConnected)return;started=started||svg.isConnected;
  if(auto){const d=Math.min(auto,9);auto-=d;turn(d)}
  for(const b of live){const vx=(b.x-b.px)*.985,vy=(b.y-b.py)*.985;b.px=b.x;b.py=b.y;b.x+=vx;b.y+=vy+.32;b.a+=vx*3}
  for(let k=0;k<5;k++){for(let i=0;i<live.length;i++)for(let j=i+1;j<live.length;j++){const a=live[i],b=live[j],dx=b.x-a.x,dy=b.y-a.y,d=Math.hypot(dx,dy)||.01;if(d<2*R){const m=(2*R-d)/d/2;a.x-=dx*m;a.y-=dy*m;b.x+=dx*m;b.y+=dy*m}}
   for(const b of live){b.x=Math.max(R+7,Math.min(303-R,b.x));b.y=Math.max(50+R,b.y);const f=floor(b.x)-R;if(b.y>f){b.y=f;b.x+=(155-b.x)*.004;b.px+=(b.x-b.px)*.12}}}
  B.forEach((b,i)=>dot[i].setAttribute('transform',`translate(${b.x.toFixed(1)} ${b.y.toFixed(1)}) rotate(${b.a.toFixed(0)})`));
  raf=requestAnimationFrame(step)}
 function turn(d){if(busy)return;ang+=d;sum+=Math.abs(d);kn.setAttribute('transform',`rotate(${ang.toFixed(1)} 90 268)`);kick(Math.min(3,Math.abs(d)*.22));if(sum>=330)drop()}
 async function drop(){busy=true;auto=0;drag=null;sum=0;navigator.vibrate?.(25);
  let e=null;try{e=await draw()}catch(x){busy=false;throw x}
  if(!e||!svg.isConnected)return;
  const b=live.reduce((a,c)=>Math.abs(c.x-155)-c.y*.6<Math.abs(a.x-155)-a.y*.6?c:a);live=live.filter(x=>x!==b);dot[B.indexOf(b)].style.display='none';
  out.innerHTML=`<g class="gw-fall"><g class="gw-bob">${cap(230,268,34,e.c)}</g></g>`;out.setAttribute('role','button');out.setAttribute('tabindex','0');out.setAttribute('aria-label','打開這顆蛋');
  let took=false;const t=()=>{if(took)return;took=true;take(e)};out.addEventListener('click',t);out.addEventListener('keydown',k=>{if(k.key==='Enter'||k.key===' '){k.preventDefault();t()}})}
 const at=e=>{const r=svg.getBoundingClientRect(),s=310/r.width;return Math.atan2((e.clientY-r.top)*s-268,(e.clientX-r.left)*s-90)*180/Math.PI};
 const no=()=>{if(svg.classList.contains('lock'))cassSay(locked)};
 knob.addEventListener('pointerdown',e=>{if(busy)return;knob.setPointerCapture(e.pointerId);drag={a:at(e),m:0}});
 knob.addEventListener('pointermove',e=>{if(!drag)return;const a=at(e),d=(a-drag.a+540)%360-180;drag.a=a;drag.m+=Math.abs(d);turn(d)});
 knob.addEventListener('pointerup',()=>{if(drag&&drag.m<12&&!busy)auto=360;drag=null});knob.addEventListener('pointercancel',()=>drag=null);
 knob.addEventListener('click',no);knob.addEventListener('keydown',e=>{if(e.key!=='Enter'&&e.key!==' ')return;e.preventDefault();if(!busy)auto=360;else no()});
 raf=requestAnimationFrame(step);return svg}

// ---------- 主畫面 ----------
let root,st={},order=[],last=null,tok=0,sending=false;
const shuffle=a=>a.map(x=>[Math.random(),x]).sort((a,b)=>a[0]-b[0]).map(x=>x[1]);
// 朋友答過、我還沒答的先問；再來是我沒答過的；最後才是答過的
function queue(){const all=Q.map((_,i)=>i),ask=(st.asks||[]).filter(i=>Q[i]),done=new Set(st.done||[]);order=[...shuffle(ask),...shuffle(all.filter(i=>!done.has(i)&&!ask.includes(i))),...shuffle(all.filter(i=>done.has(i)))]}
async function load(){st=check(await db.rpc('sw_state',{p:park.id}))?.[0]||{credits:0,ready:false,asks:[],done:[],news:false}}
const more=()=>el(moreHTML('gacha')),mineBox=(q,t)=>el(`<p class="gw-i"><small>${esc(qText(q))}</small>${esc(t)}</p>`);
const show=(...x)=>{root.replaceChildren(...x.filter(Boolean),more());scrollTo(0,0)};
const redo=()=>run(async()=>{const t=++tok;await load();if(t!==tok||!root.isConnected)return;queue();ask()});

function ask(){tok++;const i=order[0],q=Q[i],can=st.credits>0&&st.ready;
 if(can){show(spinner());return}
 const a=el(`<section class="gw-a"><h2>${q[0]}</h2><div class="gw-c">${q.slice(1).map(t=>`<button>${t}</button>`).join('')}</div><form class="gw-f"><input maxlength="60" autocomplete="off" aria-label="自己寫" placeholder="自己寫，幾個字就好"><button>放進去</button></form><button class="gw-l">換一題</button></section>`),inp=a.querySelector('input');
 a.querySelectorAll('.gw-c button').forEach(b=>b.addEventListener('click',()=>run(()=>put(i,b.textContent))));
 a.querySelector('form').addEventListener('submit',e=>{e.preventDefault();const t=inp.value.trim();t?run(()=>put(i,t)):inp.focus()});
 a.querySelector('.gw-l').addEventListener('click',()=>{order.push(order.shift());ask()});
 show(a,machine({n:st.ready?15:Math.min(15,st.credits),locked:st.credits?'現在沒有別人的蛋可以換。你的那顆還在，本機看著。':'先放一顆自己的，才能換一顆別人的。'}),st.credits?el(`<p class="hint center">你放的蛋還有 ${st.credits} 顆沒換。有別人的蛋時，回來就能轉。</p>`):null)}

async function put(i,t){if(sending)return;sending=true;const my=tok;
 try{const r=await db.rpc('sw_put',{p:park.id,n:i,txt:t});if(r.error)throw /TOO_MANY/.test(r.error.message)?new Error('今天放很多了。明天再來，本機不會跑掉。'):r.error;
  last=i;await load();if(my!==tok||!root.isConnected)return;tok++;order=order.filter(x=>x!==i);order.push(i);
  const back=btn_('收回來','gw-l',()=>run(async()=>{check(await db.rpc('sw_remove',{e:r.data}));await load();ask();cassSay('收回來了。本機沒有看到任何事情。')}));
  if(st.ready){cassSay('收到。現在可以轉了。');show(mineBox(i,t),spinner(),back)}
  else{cassSay('收到。本機先幫你保管。');show(mineBox(i,t),machine({n:Math.min(15,st.credits),locked:'還沒有別人的蛋可以換。你的那顆還在，本機看著。'}),el('<p class="center">現在還沒有別人的蛋可以換。<br>最快明天，回來就能轉。</p>'),btn_('再放一顆','',ask),back)}
 }finally{sending=false}}

function spinner(){return machine({n:15,
 draw:()=>new Promise(ok=>run(async()=>{let e=null;try{const r=await db.rpc('sw_draw',{p:park.id});if(r.error&&!/NO_COIN/.test(r.error.message))throw r.error;
    const x=r.data?.[0];
    if(!x){await load();queue();ask();cassSay(r.error?'先放一顆自己的，才能換一顆別人的。':'最後一顆剛剛被轉走了。你的那顆還在，本機看著。');return}
    questDone('gc');root.querySelector('.gw-l')?.remove();// 換走以後就不能收回來了
    if(x.kind==='old'){const c=check(await db.rpc('fr_draws',{p:park.id,only_id:x.id}))?.[0];if(c)e={old:c,c:(FCAT[c.category]||FCAT.etc)[2]};else redo()}
    else e={...x,c:COL[x.q%5]}
   }catch(err){ask();throw err}finally{ok(e)}})),
 take:e=>open(e)})}

function open(e){tok++;const next=btn_('再換一顆','cta',redo);
 if(e.old){gCur=e.old;gOpenMark(e.old.id);cassSay(gXY(e.old)?rnd(XY_LINES):'這顆是朋友以前慢慢寫的。本機一直收得很好。');show(el(gCard(e.old)),next);setTimeout(()=>gPrepImg(e.old.id),300);return}
 cassSay(last===e.q?'同一題，某個朋友是這樣答的。':last===null?'這是某個朋友放的。':'同一題沒有新的了。先給你這顆。');
 const owner=park.owner===user.id,c=el(`<article class="gw-e"><header style="background:${e.c}"><b>某個朋友</b><span>匿名</span></header><p class="gw-q">${esc(qText(e.q))}</p><h2>${esc(e.body)}</h2><div class="gw-t"><button aria-pressed="false">我也是</button><button aria-pressed="false">想聽多一點</button></div></article>`),B=[...c.querySelectorAll('.gw-t button')];
 const LINE=['明天會轉達：有一個人也是。不會說是你。','明天會轉達：有人想聽多一點。要不要說，由對方決定。'];
 B.forEach((b,k)=>b.addEventListener('click',()=>run(async()=>{const on=b.getAttribute('aria-pressed')!=='true',v=B.map((x,j)=>j===k?on:x.getAttribute('aria-pressed')==='true');
  const r=await db.rpc('sw_react',{e:e.id,a:v[0],b:v[1]});if(r.error)throw /SENT/.test(r.error.message)?new Error('已經過了午夜，昨天的回應送出去了。'):r.error;
  b.setAttribute('aria-pressed',on);cassSay(on?LINE[k]:'收回了。本機沒有看到任何事情。')})));
 show(c,next,owner?btn_('移除這顆蛋','gw-l',()=>{if(confirm('移除後，放蛋的人和轉到的人都看不到這顆了。確定嗎？'))run(async()=>{check(await db.rpc('sw_remove',{e:e.id}));await load();queue();ask();cassSay('移除了。')})}):null)}

async function main(box){box.className='gwr';root=box;last=null;const t=++tok;await load();if(t!==tok||!box.isConnected)return st;queue();ask();return st}

// ---------- 我的小事：我放的、我換到的 ----------
async function mine(box){box.className='gwr';const [M,G]=await Promise.all([db.rpc('sw_mine',{p:park.id}).then(check),db.rpc('sw_got',{p:park.id}).then(check)]);if(!box.isConnected)return;
 const nw=f=>f?'<span class="gw-n">新的</span>':'',N=['','一','兩','三','四','五','六','七','八','九'],num=n=>N[n]||n;
 const a=(M||[]).map(x=>{const r=el(`<div class="gw-r"><small>${esc(qText(x.q))}</small><p><b>${esc(x.body)}</b>${nw(x.fresh)}</p>${x.metoo?`<p>有${num(x.metoo)}個人也是。</p>`:''}${x.curious?`<p>有${num(x.curious)}個人想聽多一點。</p>`:''}${x.more?`<p>你多說了：${esc(x.more)}</p>`:x.curious?'<form class="gw-f"><input maxlength="200" autocomplete="off" aria-label="多說一點" placeholder="不說也可以"><button>說給他們聽</button></form>':''}</div>`),f=r.querySelector('form');
  f?.addEventListener('submit',e=>{e.preventDefault();const t=f.querySelector('input').value.trim();if(!t)return f.querySelector('input').focus();run(async()=>{check(await db.rpc('sw_more',{e:x.id,txt:t}));const p=document.createElement('p');p.textContent=`你多說了：${t}（明天會送到）`;f.replaceWith(p)})});
  r.append(btn_('收回這顆','gw-l',()=>{if(confirm('收回以後，換到這顆的朋友也看不到了，收到的回應會一起消失。確定嗎？'))run(async()=>{check(await db.rpc('sw_remove',{e:x.id}));r.remove()})}));return r});
 const b=(G||[]).map(x=>el(`<div class="gw-r"><small>${esc(qText(x.q))}</small><p><b>${esc(x.body)}</b>${nw(x.fresh)}</p>${x.metoo?'<p>你說：我也是。</p>':''}${x.more?`<p>對方多說了：${esc(x.more)}</p>`:x.curious?'<p>你想聽多一點。對方還沒說，也可能不說。</p>':''}</div>`));
 // 有新東西的排前面：對方多說了什麼
 const gotNew=(G||[]).some(x=>x.fresh)&&!(M||[]).some(x=>x.fresh),h=t=>el(`<h2>${t}</h2>`),none=t=>el(`<p class="gw-n0">${t}</p>`),
  A=[h('我放的'),...(a.length?a:[none('還沒放過。')])],C=[h('我換到的'),...(b.length?b:[none('還沒換過。')])];
 box.replaceChildren(...(gotNew?[...C,...A]:[...A,...C]),btn_('回轉蛋機','cta',()=>subGo('gacha','main')));
 safe(db.rpc('sw_seen',{p:park.id}))}
return {main,mine}})();
