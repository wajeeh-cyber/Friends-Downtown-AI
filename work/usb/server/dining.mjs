import {seatingMap} from './seating-map.mjs';
import {randomUUID,randomBytes,createHash} from 'node:crypto';
const err=(code,msg)=>{throw Object.assign(new Error(msg),{status:code})};
const txt=(v,n)=>typeof v==='string'&&v.trim()&&v.length<=n?v.trim():err(400,'Please check the text fields.');
const integer=(v,min,max)=>Number.isInteger(v)&&v>=min&&v<=max?v:err(400,'Number is outside the allowed range.');
const stamp=v=>typeof v==='string'&&Number.isFinite(Date.parse(v))&&Date.parse(v)>Date.now()&&Date.parse(v)<Date.now()+366*86400000?new Date(v).toISOString():err(400,'Select a future time within one year.');
const digest=s=>createHash('sha256').update(s).digest('hex');
const owner=req=>{const t=req.headers['x-table-key'];return typeof t==='string'&&/^[a-f0-9]{64}$/.test(t)?digest(t):err(403,'Device key required.');};
export function dining(db,{menu,auth,limit,transaction}) {
 db.exec(`CREATE TABLE IF NOT EXISTS dining_slots(id TEXT PRIMARY KEY,kind TEXT,label TEXT,start TEXT,end TEXT,capacity INTEGER,used INTEGER DEFAULT 0);
 CREATE TABLE IF NOT EXISTS dining_requests(id TEXT PRIMARY KEY,owner TEXT,slot TEXT,status TEXT,data TEXT);
 CREATE TABLE IF NOT EXISTS dining_groups(id TEXT PRIMARY KEY,owner TEXT,invite TEXT UNIQUE,expires INTEGER,closed INTEGER DEFAULT 0,lines TEXT DEFAULT '[]');`);
 const seating=seatingMap(db);
 const getSlot=id=>db.prepare('SELECT * FROM dining_slots WHERE id=?').get(id);
 const available=()=>db.prepare("SELECT * FROM dining_slots WHERE start>? AND used<CASE WHEN kind='table' THEN 1 ELSE capacity END ORDER BY start LIMIT 250").all(new Date().toISOString());
 function pickup(id,kind,claim=false){if(!id)return null;const s=getSlot(id);if(!s||s.kind!==kind||Date.parse(s.start)<=Date.now()||s.used>=s.capacity)err(409,'This time slot is no longer available.');if(claim)db.prepare('UPDATE dining_slots SET used=used+1 WHERE id=?').run(id);return {id:s.id,label:s.label,start:s.start,end:s.end};}
 function table(id,guests,claim=true){const s=getSlot(id);if(!s||s.kind!=='table'||s.used||s.capacity<guests||Date.parse(s.start)<=Date.now())err(409,'This table is no longer available for your party. Choose another or continue without a table.');if(claim)db.prepare('UPDATE dining_slots SET used=1 WHERE id=?').run(id);return s;}
 function orderTable(selection,req,orderId=null){
  if(!selection||typeof selection!=='object'||Array.isArray(selection))err(400,'Select a valid table.');
  const guests=integer(selection.guests,1,100),key=owner(req);
  const slot=table(txt(selection.slot,64),guests,orderId!==null);
  const details={kind:'table',label:slot.label,start:slot.start,end:slot.end,guests};
  if(orderId===null)return details;
  const id=randomUUID(),status='confirmed',data={...details,orderId};
  db.prepare('INSERT INTO dining_requests VALUES(?,?,?,?,?)').run(id,key,slot.id,status,JSON.stringify(data));
  return {id,status,...data};
 }
 function cancelOrderTable(id){
  const row=db.prepare("SELECT * FROM dining_requests WHERE id=? AND status='confirmed'").get(id);
  if(!row)return;
  db.prepare("UPDATE dining_requests SET status='cancelled' WHERE id=?").run(id);
  if(Date.parse(JSON.parse(row.data).start)>Date.now())db.prepare('UPDATE dining_slots SET used=0 WHERE id=?').run(row.slot);
 }
 const requestRows=(key)=> (key?db.prepare('SELECT id,status,data FROM dining_requests WHERE owner=? ORDER BY rowid DESC LIMIT 100').all(key):db.prepare('SELECT id,status,data FROM dining_requests ORDER BY rowid DESC LIMIT 250').all()).map(r=>({...JSON.parse(r.data),id:r.id,status:r.status}));
 async function route(req,path,method,read){
   if(!path.startsWith('/api/dining/')&&!path.startsWith('/api/manage/dining/'))return;
   const staff=path.startsWith('/api/manage/');if(staff)auth(req);
   const endpoint=path.split('/').at(-1);
   if(!staff&&endpoint==='floor-plan'&&method==='GET')return seating.view(new URL(req.url,'http://local').searchParams.get('at'));
   if(!staff&&endpoint==='table-slots'&&method==='GET'){
     const search=new URL(req.url,'http://local').searchParams;
     const day=search.get('date'),guests=integer(Number(search.get('guests')),1,100);
     if(!/^\d{4}-\d{2}-\d{2}$/.test(day??''))err(400,'Select a valid date.');
     const start=Date.parse(day+'T00:00:00+05:00');
     if(!Number.isFinite(start)||new Date(start+18000000).toISOString().slice(0,10)!==day)err(400,'Select a valid date.');
     return db.prepare("SELECT id,label,start,end,capacity FROM dining_slots WHERE kind='table' AND used=0 AND capacity>=? AND start>=? AND start>? AND start<? ORDER BY start,capacity,label")
       .all(guests,new Date(start).toISOString(),new Date().toISOString(),new Date(start+86400000).toISOString());
   }
   if(staff&&endpoint==='map-tables'){auth(req,['admin']);if(method==='GET')return seating.positions();if(method==='PUT')return seating.mapTable(await read());if(method==='DELETE')return seating.remove((await read()).label);}
   if(method==='GET'&&endpoint==='slots')return staff?db.prepare('SELECT * FROM dining_slots WHERE end>? ORDER BY start LIMIT 250').all(new Date().toISOString()):available();
   if(staff&&endpoint==='slots'&&method==='POST'){auth(req,['admin']);const b=await read();if(!['pickup','delivery','table'].includes(b.kind))err(400,'Invalid slot type.');const start=stamp(b.start),end=stamp(b.end),label=txt(b.label,60),capacity=integer(b.capacity,1,100);if(end<=start)err(400,'End must follow start.');
    if(b.kind==='table'&&db.prepare("SELECT 1 FROM dining_slots WHERE kind='table' AND lower(label)=lower(?) AND start<? AND end>?").get(label,end,start))err(409,'Table slots must not overlap.');const id=randomUUID();db.prepare('INSERT INTO dining_slots VALUES(?,?,?,?,?,?,0)').run(id,b.kind,label,start,end,capacity);return {id};}
   if(staff&&endpoint==='slots'&&method==='DELETE'){auth(req,['admin']);const {id}=await read();if(!db.prepare('DELETE FROM dining_slots WHERE id=? AND used=0').run(txt(id,64)).changes)err(409,'Slot is in use or missing.');return {ok:true};}
   if(endpoint==='requests'&&method==='GET')return requestRows(staff?null:owner(req));
   if(!staff&&endpoint==='requests'&&method==='POST'){const key=owner(req),b=await read();limit('dining:'+req.socket.remoteAddress,12);const guests=integer(b.guests,1,100),id=randomUUID();return transaction(()=>{
     let data,slot=null,status;if(b.kind==='table'){const s=table(txt(b.slot,64),guests);data={kind:'table',label:s.label,start:s.start,end:s.end,guests};slot=s.id;status='confirmed';}
     else if(b.kind==='occasion'){data={kind:'occasion',label:txt(b.label,70),start:stamp(b.start),guests,budget:integer(b.budget,0,1000000),note:typeof b.note==='string'&&!b.note.trim()?'':txt(b.note,500)};status='awaiting staff';}
     else err(400,'Invalid request.');db.prepare('INSERT INTO dining_requests VALUES(?,?,?,?,?)').run(id,key,slot,status,JSON.stringify(data));return {id,status,...data};});}
   if(endpoint==='requests'&&method==='PATCH'){const key=staff?null:owner(req),b=await read();return transaction(()=>{const r=db.prepare('SELECT * FROM dining_requests WHERE id=?').get(txt(b.id,64));if(!r||(!staff&&r.owner!==key))err(404,'Request not found.');const d=JSON.parse(r.data);
    if(d.orderId)err(409,'This table is linked to an order. Contact the restaurant to make changes.');
    if(['cancelled','declined'].includes(r.status)||Date.parse(d.start)<=Date.now())err(409,'Contact staff about this request.');
    let status=b.status,slot=r.slot;if(status==='reschedule'&&d.kind==='table'){const guests=integer(b.guests,1,100);db.prepare('UPDATE dining_slots SET used=0 WHERE id=?').run(slot);const s=table(txt(b.slot,64),guests);Object.assign(d,{start:s.start,end:s.end,label:s.label,guests});slot=s.id;status='confirmed';}
    else if(status==='cancelled'){if(slot)db.prepare('UPDATE dining_slots SET used=0 WHERE id=?').run(slot);}
    else if(!(staff&&d.kind==='occasion'&&r.status==='awaiting staff'&&['confirmed','declined'].includes(status)))err(400,'Invalid change.');
    db.prepare('UPDATE dining_requests SET status=?,slot=?,data=? WHERE id=?').run(status,slot,JSON.stringify(d),r.id);return {status};});}
   if(!staff&&endpoint==='group'&&method==='POST'){const key=owner(req);limit('group:'+req.socket.remoteAddress,10);db.prepare('DELETE FROM dining_groups WHERE expires<?').run(Date.now());const id=randomUUID(),invite=randomBytes(24).toString('hex');db.prepare('INSERT INTO dining_groups(id,owner,invite,expires) VALUES(?,?,?,?)').run(id,key,digest(invite),Date.now()+86400000);return {id,invite};}
   if(!staff&&endpoint==='group-items'&&method==='POST'){const b=await read(),r=db.prepare('SELECT * FROM dining_groups WHERE invite=? AND expires>? AND closed=0').get(digest(txt(b.invite,60)),Date.now());if(!r)err(404,'Invite expired or closed.');const lines=JSON.parse(r.lines);if(lines.length>=30)err(409,'Group bag is full.');
    const p=menu().find(x=>x.id===b.productId&&x.available),v=p?.variants.find(x=>x.name===b.variant);if(!v)err(409,'Refresh the menu and choose an available portion.');
    const addons=b.addons??[];if(!Array.isArray(addons)||new Set(addons).size!==addons.length||addons.some(n=>!p.addons.some(a=>a.name===n)))err(400,'Invalid extras.');
    const spice=b.spice||'Normal';if(!(p.spiceOptions??(p.catalog==='downtown'?['Normal']:['Mild','Normal','Hot'])).includes(spice))err(400,'Invalid spice.');
    lines.push({participant:txt(b.participant,40),productId:p.id,name:p.name,variant:v.name,quantity:integer(b.quantity,1,20),addons,spice,instructions:b.instructions?txt(b.instructions,240):''});db.prepare('UPDATE dining_groups SET lines=? WHERE id=?').run(JSON.stringify(lines),r.id);return {ok:true};}
   if(!staff&&endpoint==='group-review'&&method==='POST'){const key=owner(req),b=await read(),r=db.prepare('SELECT * FROM dining_groups WHERE id=? AND owner=? AND expires>?').get(txt(b.id,64),key,Date.now());if(!r)err(404,'Group not found or expired.');if(b.close===true)db.prepare('UPDATE dining_groups SET closed=1 WHERE id=?').run(r.id);return {closed:!!r.closed||b.close===true,lines:JSON.parse(r.lines)};}
   err(404,'Not found.');
 }
 return {route,pickup,available,orderTable,cancelOrderTable};
}
