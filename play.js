// 射居民、疊居民。畫角色用 index.html 裡的 BODY、AV、INK、avEyes、avHat、normAv、EXTRA_NPC，所以要在它後面載入；疊居民還需要 matter.min.js。
// Play.open(種類, 容器, 存取, 我的 id, 居民, 先射誰)：容器離開畫面後會自己停下來。
// 存取：field() 大家現在躺在哪、shoot(對象,公尺)、tower() 目前的塔、put(版本,居民們,倒了沒) 存好回傳新版本，別人先放了就回傳 null。
{
const W=400,I='#40382e',M=()=>window.Matter,R=(a,b)=>a+Math.random()*(b-a),rnd=a=>a[Math.floor(Math.random()*a.length)],clamp=(v,a,b)=>Math.max(a,Math.min(b,v)),r2=v=>Math.round(v*100)/100;
const calm=()=>matchMedia('(prefers-reduced-motion:reduce)').matches;
let H=600,K=1,x=null,shake=0;
// ===== 聲音 =====
let ac,mute=false;try{mute=localStorage.getItem('ap-playmute')==='1'}catch(e){}
const wake=()=>{try{ac=ac||new AudioContext();ac.resume()}catch(e){}};
function snd(f,f2,d,type='sine',v=.2,at=0){if(!ac||mute)return;const o=ac.createOscillator(),g=ac.createGain(),t=ac.currentTime+at;o.type=type;o.frequency.setValueAtTime(f,t);o.frequency.exponentialRampToValueAtTime(Math.max(20,f2),t+d);g.gain.setValueAtTime(v,t);g.gain.exponentialRampToValueAtTime(.0001,t+d);o.connect(g).connect(ac.destination);o.start(t);o.stop(t+d)}
const boing=()=>snd(180,620,.28),thud=(v=.3)=>snd(120,45,.16,'sine',v),pop=()=>snd(420,760,.09,'triangle',.16),honk=()=>{snd(330,250,.13,'sawtooth',.09);snd(300,220,.2,'sawtooth',.09,.14)},toot=()=>snd(150,65,.34,'sawtooth',.13),down=()=>snd(700,90,.7,'triangle',.18),aah=()=>snd(520,900,.3,'triangle',.12);
// ===== 角色圖 =====
const img=s=>{const i=new Image();i.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(s.replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" '));return i};
const SCARE=(b)=>{const [a,c]=b.face,r=b.er*1.15;return [-1,1].map(k=>`<circle cx="${a+k*r*1.05}" cy="${c-4}" r="${r}" fill="#fff" ${INK}/><circle cx="${a+k*r*1.05}" cy="${c-4}" r="4" fill="${I}"/>`).join('')+`<ellipse cx="${a}" cy="${c+r*1.75}" rx="${r*.6}" ry="${r*.75}" fill="#9b3d45" ${INK}/>`};
const SP={};
function sprite(raw){const a=normAv(raw),k=Object.values(a).join();if(SP[k])return SP[k];const b=BODY[a.species],c=AV.colors[a.color],w=face=>img(`<svg viewBox="0 0 300 260" width="600" height="520">${b.arms.map(l=>`<path d="M${l[0]} ${l[1]}L${l[2]} ${l[3]}" fill="none" stroke="${I}" stroke-width="5" stroke-linecap="round"/>`).join('')}<path d="${b.d}" fill="${c}" stroke="${I}" stroke-width="5" stroke-linejoin="round"/>${face}${avHat(a.hat,b.top[0],b.top[1])}</svg>`);
 return SP[k]={ok:w(avEyes(a.expr,b.face[0],b.face[1],b.er,c)),bad:w(SCARE(b))}}
const stone=eyes=>img(EXTRA_NPC.s(240).replace(/<path d="M38 58h16M66 58h16"\/><circle.*?<path d="M50 78h20"\/>/,eyes));
const ST={calm:img(EXTRA_NPC.s(240)),zz:stone('<path d="M37 60q9 8 18 0M65 60q9 8 18 0" fill="none"/><ellipse cx="60" cy="79" rx="5" ry="4" fill="#40382e"/>'),half:stone('<path d="M37 60q9 8 18 0" fill="none"/><path d="M65 58h18"/><circle cx="74" cy="63" r="3.5" fill="#40382e"/><path d="M52 79h16"/>'),mad:stone('<circle cx="45" cy="58" r="12" fill="#fff"/><circle cx="76" cy="58" r="12" fill="#fff"/><circle cx="42" cy="59" r="4" fill="#40382e"/><circle cx="73" cy="59" r="4" fill="#40382e"/><path d="M32 42l20 8M88 42l-20 8M48 80q12-9 24 0" fill="none"/>')};
// ===== 畫圖工具 =====
const put=(im,X,Y,w,h,r=0,sx=1,sy=1)=>{if(!im.complete||!im.naturalWidth)return;x.save();x.translate(X,Y);x.rotate(r);x.scale(sx,sy);x.drawImage(im,-w/2,-h/2,w,h);x.restore()};
const shape=(f,fill,lw=4)=>{x.beginPath();f();if(fill){x.fillStyle=fill;x.fill()}if(lw){x.strokeStyle=I;x.lineWidth=lw;x.lineJoin=x.lineCap='round';x.stroke()}};
const box=(a,b,w,h,r,fill,lw)=>shape(()=>x.roundRect(a,b,w,h,r),fill,lw),oval=(a,b,r,q,fill,lw)=>shape(()=>x.ellipse(a,b,r,q,0,0,7),fill,lw);
const say=(t,X,Y,s=20,c=I,al='center')=>{x.font=`800 ${s}px system-ui,'PingFang TC','Noto Sans TC',sans-serif`;x.textAlign=al;x.lineJoin='round';x.lineWidth=s/4;x.strokeStyle='#fffaf0';x.strokeText(t,X,Y);x.fillStyle=c;x.fillText(t,X,Y)};
const toast=(X,Y,s=1,r=0)=>{x.save();x.translate(X,Y);x.rotate(r);x.scale(s,s);shape(()=>{x.moveTo(-17,16);x.lineTo(-17,-4);x.bezierCurveTo(-28,-20,-8,-22,0,-20);x.bezierCurveTo(8,-22,28,-20,17,-4);x.lineTo(17,16);x.closePath()},'#d99a4e',3.5);shape(()=>x.roundRect(-11,-11,22,21,5),'#fbe3ae',0);x.restore()};
let puffs=[];const puff=(X,Y,n=8,c='#fffaf0',v=3)=>{for(let i=0;i<n;i++)puffs.push({x:X,y:Y,a:R(-v,v),b:R(-v,v*.4),r:R(4,11),l:1,c})};
const drawPuffs=()=>{for(const p of puffs){x.globalAlpha=Math.max(0,p.l);oval(p.x,p.y,p.r*(1.6-p.l*.6),p.r*(1.6-p.l*.6),p.c,2);x.globalAlpha=1}},stepPuffs=()=>{puffs=puffs.filter(p=>(p.x+=p.a,p.y+=p.b,p.a*=.95,p.l-=.035)>0)};
const cloud=(X,Y,s)=>{x.globalAlpha=.75;[[0,0,34],[30,6,24],[-30,7,22]].forEach(([a,b,r])=>oval(X+a*s,Y+b*s,r*s*1.2,r*s*.75,'#fffaf0',0));x.globalAlpha=1};
const again=(t,y)=>{if(t>45)say('點一下再來',W/2,y,18)};
// ===== 射居民：把朋友射出去，他會一直躺在落地的地方，直到有人再射他 =====
const LAND=['原本只是要去買早餐。','這裡沒有訊號。','他說他很好。','他決定住在這裡。','下次請先問過他。','走回去要很久。'];
const Fling=(C)=>({
 async init(){this.pals={};this.i=Math.max(0,C.order.indexOf(C.first));for(const f of await C.store.field())if(C.people[f.target])this.pals[f.target]=f.m;this.start()},
 start(){this.u=C.order[this.i];this.sp=sprite(C.people[this.u].avatar);this.p={x:0,y:-70,vx:0,vy:0,r:0};this.m='aim';this.pull=null;this.nx=520;this.cx=0;this.cy=0;this.gas=3;this.over=0;this.sq=0;this.t=0;this.line=rnd(LAND);
  this.ob=Object.entries(this.pals).filter(([u,m])=>u!==this.u&&m>=5).map(([u,m])=>({k:'pal',u,x:m*50,t:0,sp:sprite(C.people[u].avatar)}));C.swap(true)},
 swap(){this.i=(this.i+1)%C.order.length;pop();this.start()},
 down(q){if(this.m==='end'){if(this.over>40)this.start();return}if(this.m==='aim'){this.pull={ox:q.x,oy:q.y,x:0,y:0};return}if(this.gas>0){this.gas--;const p=this.p;p.vy=Math.min(p.vy,0)-10;p.vx+=3.5;puff(p.x-20,p.y+20,9,'#dce8b8');toot();this.sq=.7}},
 move(q){if(!this.pull)return;const a=q.x-this.pull.ox,b=q.y-this.pull.oy,d=Math.hypot(a,b),k=Math.min(1,120/(d||1));this.pull.x=a*k;this.pull.y=b*k},
 up(){const l=this.pull;if(!l)return;this.pull=null;if(Math.hypot(l.x,l.y)<25)return;const p=this.p;p.x=l.x;p.y=-70+Math.min(l.y,45);p.vx=Math.max(-6,-l.x*.19);p.vy=-l.y*.19;this.m='fly';shake=6;C.swap(false);boing();aah()},
 cancel(){this.pull=null},
 land(){this.m='end';const m=clamp(Math.round(this.p.x/50),0,99999);this.res=m;this.pals[this.u]=m;snd(300,240,.2,'triangle');C.tell(`${C.name(this.u)}飛了 ${m} 公尺。`);C.swap(true);C.save(()=>C.store.shoot(this.u,m))},
 step(){this.t++;const p=this.p;while(this.nx<p.x+1400){const X=this.nx;this.nx+=R(210,390);if(!this.ob.some(o=>o.k==='pal'&&Math.abs(o.x-X)<100))this.ob.push({k:rnd(['tramp','goose','goose','toast','toast','tramp','stone']),x:X,h:R(150,330),t:0})}
  for(const o of this.ob)if(o.t)o.t=Math.max(0,o.t-.05);this.sq*=.88;
  if(this.m==='fly'){p.vy+=.42;p.vx*=.999;p.x+=p.vx;p.y+=p.vy;p.r+=p.vx*.018;
   for(const o of this.ob){if(o.used)continue;const oy=o.k==='toast'?-o.h:-28;if(Math.abs(p.x-o.x)<46+Math.abs(p.vx)/2&&Math.abs(p.y-oy)<52){
     if(o.k==='tramp'&&p.vy>0){p.vy=-Math.max(15,Math.abs(p.vy)*1.05);p.vx+=2;boing()}
     else if(o.k==='goose'){p.vx=Math.abs(p.vx)+6;p.vy=-R(9,14);honk();shake=9;puff(o.x,-40,10)}
     else if(o.k==='toast'){p.vx+=5;p.vy=-9;pop();snd(500,1200,.25,'triangle',.15);puff(o.x,oy,8,'#f0c94a')}
     else if(o.k==='stone'&&p.vx>0){p.vx*=-.35;p.vy=-8;p.x=o.x-50;thud(.6);shake=16}
     else if(o.k==='pal'){p.vx=Math.abs(p.vx)*.7+7;p.vy=-13;boing();aah();shake=10;puff(o.x,-30,10)}
     else continue;o.t=1;o.used=1;this.sq=1}}
   if(p.y>-24){p.y=-24;if(p.vy>2.5){thud(Math.min(.4,p.vy*.025));puff(p.x,0,5,'#c8dca8');this.sq=Math.min(1,p.vy/14);p.vy*=-.5;p.vx*=.8}else{p.vy=0;p.vx*=.95}if(Math.abs(p.vx)<.25&&!p.vy)this.land()}}
  if(this.m==='end')this.over++;
  const tx=this.m==='aim'?0:p.x+p.vx*7,ty=Math.min(0,p.y+H*.42);this.cx+=(tx-this.cx)*.14;this.cy+=(ty-this.cy)*.14},
 draw(){const g=H-130,p=this.p;x.fillStyle='#cfe3e6';x.fillRect(0,0,W,H);const L=(k,s)=>{const o=((this.cx*k)%s+s)%s;return i=>i*s-o};
  const f=L(.15,300);for(let i=-1;i<3;i++)cloud(f(i)+60,130+(i&1)*70-this.cy*.15,1.1);const h=L(.35,360);for(let i=-1;i<3;i++)shape(()=>x.ellipse(h(i)+100,g+40-this.cy*.6,230,130,0,0,7),'#c2d9ae',0);
  x.save();x.translate(130-this.cx,g-this.cy);const a=this.cx-140,b=this.cx+290;x.fillStyle='#a6c78a';x.fillRect(a,0,b-a,H+600);for(let i=Math.floor(a/90);i<b/90;i++)shape(()=>{x.moveTo(i*90,14);x.lineTo(i*90+6,4);x.lineTo(i*90+12,14)},null,2.5);
  for(let i=1;i<=Math.ceil(b/1000);i++){const q=i*1000;if(q>a-60){box(q-4,-64,8,64,2,'#c68c40',3);box(q-36,-92,72,32,8,'#fffaf0',3);x.font='800 17px system-ui';x.textAlign='center';x.fillStyle=I;x.fillText(q/50+' m',q,-70)}}
  for(const o of this.ob){if(o.x<a-90||o.x>b+90)continue;const s=o.t;if(o.k==='tramp'){shape(()=>{x.moveTo(o.x-34,-22);x.lineTo(o.x-40,0);x.moveTo(o.x+34,-22);x.lineTo(o.x+40,0)},null);shape(()=>{x.moveTo(o.x-46,-26);x.quadraticCurveTo(o.x,-26+Math.sin(s*9)*26*s,o.x+46,-26)},null,9);x.strokeStyle='#e07a6a';x.lineWidth=4;x.stroke()}
   else if(o.k==='goose'){x.save();x.translate(o.x+s*20,s?-s*30:0);x.rotate(-s*.8);shape(()=>{x.moveTo(-6,-12);x.lineTo(-8,0);x.moveTo(6,-12);x.lineTo(8,0)},null,4);shape(()=>{x.moveTo(-34,-34);x.quadraticCurveTo(-22,-6,6,-10);x.quadraticCurveTo(26,-14,20,-36);x.lineTo(20,-62);x.quadraticCurveTo(14,-78,2,-72);x.quadraticCurveTo(-6,-60,4,-54);x.quadraticCurveTo(6,-38,-12,-38);x.closePath()},'#fffefa');shape(()=>{x.moveTo(-2,-68);x.lineTo(-20,-62);x.lineTo(-3,-58);x.closePath()},'#e8834a',3);oval(6,-66,2,2,I,0);x.restore()}
   else if(o.k==='toast'){if(!o.used||s)toast(o.x,-o.h+Math.sin(this.t*.06+o.x)*7,1.25+s,s*3)}else if(o.k==='pal'){x.save();x.translate(o.x,-24-Math.sin(s*3.14)*70);x.rotate(1.35+s*6);const im=s?o.sp.bad:o.sp.ok;if(im.complete)x.drawImage(im,-105,-76,210,182);x.restore();if(!s)say(C.name(o.u),o.x,-84,16)}else put(s?ST.mad:ST.calm,o.x,-38,92,84,s*.2)}
  // 彈弓
  shape(()=>{x.moveTo(0,0);x.lineTo(0,-40);x.moveTo(-22,-84);x.quadraticCurveTo(-22,-42,0,-40);x.quadraticCurveTo(22,-42,22,-84)},null,13);x.strokeStyle='#c68c40';x.lineWidth=7;x.stroke();
  const l=this.pull,X=this.m==='aim'?(l?l.x:0):p.x,Y=this.m==='aim'?-70+(l?Math.min(l.y,45):Math.sin(this.t*.06)*3):p.y;
  if(this.m==='aim'){shape(()=>{x.moveTo(-22,-80);x.lineTo(X-6,Y+8);x.lineTo(22,-80)},null,5);if(l){x.fillStyle=I;for(let i=1;i<9;i++){const k=i*3.2;x.globalAlpha=1-i/10;x.beginPath();x.arc(X-l.x*.19*k,Y-l.y*.19*k+.21*k*k,4,0,7);x.fill()}x.globalAlpha=1}}
  x.save();x.translate(X,Y);x.rotate(this.m==='aim'?(l?l.x*.003:0):p.r);const s=this.sq*.28;x.scale(1+s,1-s);const im=this.m==='fly'||l?this.sp.bad:this.sp.ok;if(im.complete)x.drawImage(im,-105,-76,210,182);x.restore();
  drawPuffs();x.restore();
  if(this.m==='aim'){say(C.name(this.u),130,g+34,20);if(!l)say('往後拉，放手',W/2,H*.3,24)}
  if(this.m==='fly'){for(let i=0;i<3;i++){x.globalAlpha=i<this.gas?1:.2;oval(W/2-34+i*34,H-40,13,11,'#dce8b8',3)}x.globalAlpha=1;if(this.gas===3)say('空中點一下，會放屁',W/2,H-68,17)}
  if(this.m!=='aim')say(Math.max(0,Math.round(p.x/50))+' m',W/2,H*.18,34);if(this.m==='end'){say(this.line,W/2,H*.18+38,19);again(this.over,H*.18+70)}}});
// ===== 疊居民：全樂園疊同一座塔。弄倒的人變成下一座塔的地基 =====
const HULL={};
function hull(sp){if(HULL[sp])return HULL[sp];const p=document.createElementNS('http://www.w3.org/2000/svg','path');p.setAttribute('d',BODY[sp].d);const n=p.getTotalLength(),v=[];for(let i=0;i<30;i++){const q=p.getPointAtLength(n*i/30);v.push({x:q.x,y:q.y})}return HULL[sp]=M().Vertices.hull(M().Vertices.clockwiseSort(v))}
const piece=(u,l,s)=>{const a=normAv(l),v=hull(a.species),c=M().Vertices.centre(v);return {u,l:a,s,c,sp:sprite(a),v:v.map(p=>({x:(p.x-c.x)*s,y:(p.y-c.y)*s}))}};
const Stack=(C)=>({
 async init(){this.py=H-150;this.t=0;this.cam=0;await this.load(await C.store.tower());this.poll=setInterval(()=>this.sync(),8000)},
 stop(){clearInterval(this.poll)},
 body(h,X,Y,r){const b=M().Bodies.fromVertices(X,Y,[h.v.map(p=>({...p}))],{friction:1.5,frictionStatic:4,restitution:0,density:.002});M().Body.setAngle(b,r);b.h=h;b.age=0;b.was=0;M().Composite.add(this.e.world,b);this.list.push(b);return b},
 // 兩次放手之間整座塔固定不動，等新的人真的碰到它才開始受力：存起來和重新打開都是同一個樣子，也不會自己倒
 free(){if(this.frozen){this.frozen=false;for(const o of this.list)if(o.isStatic)M().Body.setStatic(o,false)}},
 load(t){this.v=t.v;this.e=M().Engine.create({positionIterations:10,velocityIterations:8});this.list=[];this.over=0;this.wait=0;this.still=0;this.live=null;this.saving=0;this.frozen=true;this.fell=t.fell_by&&t.items.length<2?{u:t.fell_by,n:t.fell_n}:null;
  M().Composite.add(this.e.world,M().Bodies.rectangle(W/2,this.py+12,250,24,{isStatic:true,friction:1.5}));
  for(const i of t.items||[]){const b=this.body(piece(i.u,i.l,clamp(+i.s||.55,.4,.75)),0,0,+i.a||0);M().Body.setPosition(b,{x:+i.x||0,y:this.py+(+i.y||0)});M().Body.setStatic(b,true);b.hit=1}
  this.n=this.list.length;this.next()},
 async sync(){if(document.hidden||this.over||this.live||this.saving||!this.hang)return;const v=this.v;let t;try{t=await C.store.tower()}catch(e){return}if(t.v!==v&&v===this.v&&!this.over&&!this.live&&!this.saving){this.load(t);pop()}},
 next(){let u;do u=rnd(C.order);while(C.order.length>1&&u===this.lastU);this.lastU=u;this.hang=piece(u,C.people[u].avatar,r2(R(.45,.62)));this.hang.r=rnd([0,0,0,0,.35,-.35])},
 top(){return Math.min(this.py,...this.list.map(b=>b.bounds.min.y))},
 cx(){return W/2+Math.sin(this.t*(.024+Math.min(this.n,12)*.0012))*135},
 snap(){return this.list.map(b=>({u:b.h.u,l:b.h.l,s:b.h.s,x:r2(b.position.x),y:r2(b.position.y-this.py),a:r2(b.angle*100)/100}))},
 down(){if(this.over){if(this.over>60&&!this.saving&&this.base)this.load(this.base);return}if(!this.hang||this.live)return;const h=this.hang;this.live=this.body(h,this.cx(),this.cam+112,h.r);this.hang=null;this.still=0;this.fell=null;aah()},
 // 一次存一個。別人剛好先放了，就換成最新的塔
 put(items,fell){this.saving++;const go=async()=>{const e=this.e;try{const v=await C.store.put(this.v,items,fell);if(e!==this.e)return;
   if(v==null){const t=await C.store.tower();if(e!==this.e)return;C.note('有人剛好先放了一個，換成最新的塔。');this.saving=1;if(fell)this.base=t;else this.load(t)}else{this.v=v;if(fell)this.base={v,items,fell_by:C.me,fell_n:this.n}}}
   catch(err){C.fail(err);if(e===this.e&&fell)this.base={v:this.v,items,fell_by:C.me,fell_n:this.n}}finally{if(e===this.e)this.saving=Math.max(0,this.saving-1)}};
  this.q=(this.q||Promise.resolve()).then(go)},
 step(){this.t++;M().Engine.update(this.e,1000/60);
  for(const b of this.list){b.age++;if(b.hit&&!b.isStatic){const c=b.speed<.6?.55:1;M().Body.setAngularVelocity(b,b.angularVelocity*.88*c);M().Body.setVelocity(b,{x:b.velocity.x*.95*c,y:b.velocity.y})}// 幾乎不動時多一點摩擦，不然會慢慢滑下去
   if(!b.hit&&b.age>4&&b.speed<b.was*.6){b.hit=1;b.sq=1;thud(.35);puff(b.position.x,b.bounds.max.y,5);this.free()}
   b.was=b.speed;if(b.sq)b.sq=Math.max(0,b.sq-.09)}
  if(!this.over&&this.list.some(b=>b.position.y>this.py+90)){this.over=1;this.hang=null;this.n=Math.max(0,this.list.length-(this.live?1:0));this.live=null;shake=14;down();C.tell(`疊到 ${this.n} 個，倒了。`);
   this.free();
   const h=piece(C.me,C.people[C.me].avatar,.6),lo=Math.max(...h.v.map(p=>p.y));this.base=null;this.put([{u:C.me,l:h.l,s:.6,x:W/2,y:r2(-lo),a:0}],true)}
  if(this.over)this.over++;
  else if(this.live){this.wait++;this.still=this.live.hit&&this.list.every(b=>b.speed<.12)?this.still+1:0;if(this.still>15||this.wait>300){this.frozen=true;for(const b of this.list)M().Body.setStatic(b,true);this.live=null;this.wait=0;this.n=this.list.length;pop();C.tell(`現在 ${this.n} 個。`);this.put(this.snap(),false);this.next()}}
  this.cam+=((this.over?0:Math.min(0,this.top()-H*.52))-this.cam)*.07},
 draw(){x.fillStyle='#cfe3e6';x.fillRect(0,0,W,H);const c=this.cam;for(let i=0;i<12;i++)cloud([70,310,180,330,60][i%5],H*.7-i*230-c*.5,.7+[.5,.3,.7,.6,.4][i%5]);
  x.save();x.translate(0,-c);shape(()=>x.ellipse(W/2,this.py+190,330,110,0,0,7),'#a6c78a',0);const w=clamp(this.list.reduce((a,b)=>a+(b.position.x-W/2),0)/900,-.1,.1);put(this.over?ST.mad:ST.calm,W/2,this.py+70,130,120,w);box(W/2-125,this.py,250,24,8,'#e3a85a');
  for(const b of this.list){const h=b.h,p=b.position,s=h.s,bad=!b.isStatic&&(b.speed>2.2||(this.over&&b.speed>.3));x.save();x.translate(p.x,p.y);if(b.sq)x.scale(1+b.sq*.13,1-b.sq*.13);x.rotate(b.angle);const im=bad?h.sp.bad:h.sp.ok;if(im.complete)x.drawImage(im,-h.c.x*s,-h.c.y*s,300*s,260*s);x.restore()}
  drawPuffs();x.restore();
  if(this.hang){const h=this.hang,X=this.cx();shape(()=>{x.moveTo(X,0);x.lineTo(X,70)},null,4);oval(X,76,8,8,'#e07a6a');x.save();x.translate(X,112);x.rotate(h.r+Math.cos(this.t*.03)*.06);if(h.sp.ok.complete)x.drawImage(h.sp.ok,-h.c.x*h.s,-h.c.y*h.s,300*h.s,260*h.s);x.restore();say(C.name(h.u),X,184,17);
   if(this.fell){say(`${C.name(this.fell.u)}弄倒了上一座`,W/2,H*.44,20);say('現在在最底下',W/2,H*.44+30,20)}else if(!this.tried)say('點一下放手',W/2,H*.44,22)}
  if(!this.over)say(this.n+' 個',18,H-24,22,I,'left');
  if(this.over){say(`疊到 ${this.n} 個，倒了`,W/2,H*.26,32);say('你是下一座塔的地基',W/2,H*.26+38,19);if(this.base)again(this.over,H*.26+70)}}});
// ===== 外框 =====
window.Play={open(kind,el,store,me,people,first,note=()=>{}){
 el.innerHTML='<canvas aria-label="遊戲畫面"></canvas><div class="toy-b"><button type="button" class="toy-sw" hidden>換一位</button><button type="button" class="toy-mu"></button></div><p class="sr" role="status"></p>';
 const cv=el.querySelector('canvas'),sw=el.querySelector('.toy-sw'),mu=el.querySelector('.toy-mu'),sr=el.querySelector('.sr'),ids=Object.keys(people);
 const fail=e=>{console.warn(e);note('這次沒存到，先當作沒發生。')};
 const C={store,me,people,first,note,fail,order:[...ids.filter(u=>u!==me).sort(()=>Math.random()-.5),me],name:u=>u===me?'你':[...String(people[u]?.name||'某位居民')].slice(0,8).join(''),tell:t=>{sr.textContent=t},swap:v=>{sw.hidden=!v||ids.length<2},save:async f=>{try{await f()}catch(e){fail(e)}}};
 const G=(kind==='fling'?Fling:Stack)(C);puffs=[];shake=0;x=cv.getContext('2d');
 const size=()=>{const r=cv.getBoundingClientRect(),d=Math.min(3,devicePixelRatio||1);cv.width=r.width*d;cv.height=r.height*d;K=cv.width/W;const h=cv.height/K;if(G.py)for(const b of G.list){M().Body.setPosition(b,{x:b.position.x,y:b.position.y+h-H})}if(G.py){G.py=h-150;const p=M().Composite.allBodies(G.e.world).find(b=>!b.h);M().Body.setPosition(p,{x:W/2,y:G.py+12})}H=h};
 size();const ro=new ResizeObserver(size);
 const at=e=>{const r=cv.getBoundingClientRect();return{x:(e.clientX-r.left)/r.width*W,y:(e.clientY-r.top)/r.height*H}};
 let ready=false;const on=f=>e=>{if(ready&&e.isPrimary)f(e)};
 cv.onpointerdown=on(e=>{if(e.button>0)return;e.preventDefault();wake();try{cv.setPointerCapture(e.pointerId)}catch(_){}G.down(at(e));if(kind==='stack')G.tried=true});cv.onpointermove=on(e=>G.move?.(at(e)));cv.onpointerup=on(()=>G.up?.());cv.onpointercancel=on(()=>G.cancel?.());cv.oncontextmenu=e=>e.preventDefault();
 sw.onclick=()=>{wake();if(ready&&G.m!=='fly')G.swap()};const mt=()=>{mu.textContent=mute?'打開聲音':'關掉聲音'};mt();mu.onclick=()=>{mute=!mute;wake();try{localStorage.setItem('ap-playmute',mute?'1':'0')}catch(e){}mt()};
 let last=0,acc=0;const loop=t=>{if(!cv.isConnected){G.stop?.();ro.disconnect();return}requestAnimationFrame(loop);const d=Math.min(60,t-last);last=t;if(!ready)return;acc+=d;while(acc>=16.6){acc-=16.6;G.step();stepPuffs();shake*=.86}
  x.setTransform(K,0,0,K,0,0);x.save();if(shake>.5&&!calm())x.translate(R(-shake,shake)*.6,R(-shake,shake)*.6);G.draw();x.restore()};
 const p=G.init().then(()=>{ready=true;ro.observe(cv)});requestAnimationFrame(loop);return {ready:p,G}}};
}
