import {identifyFood} from './food-photo.mjs';
import {dining} from './dining.mjs';
import {foodMedia} from './media-store.mjs';
import http from 'node:http';
import {createAssistant,publicKnowledge} from './assistant.mjs';
import {DatabaseSync} from 'node:sqlite';
import {randomBytes,scryptSync,timingSafeEqual,createHash} from 'node:crypto';
import {mkdirSync,readFileSync} from 'node:fs';
import {dirname,join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {settings as defaults} from './seed.mjs';
import {installCatalog,customerProduct} from './menu/catalog.mjs';

const here=dirname(fileURLToPath(import.meta.url));
const digest=s=>createHash('sha256').update(s).digest('hex');
const token=()=>randomBytes(32).toString('hex');
const fail=(status,message)=>{throw Object.assign(new Error(message),{status});};
const str=(v,label,max=200)=>{if(typeof v!=='string'||!v.trim()||v.length>max)fail(400,`Invalid ${label}`);return v.trim();};
const number=(v,label,min=0,max=100000)=>{if(!Number.isInteger(v)||v<min||v>max)fail(400,`Invalid ${label}`);return v;};
const hashPassword=(password,salt=randomBytes(16).toString('hex'))=>`${salt}:${scryptSync(password,salt,64).toString('hex')}`;
const verify=(password,encoded)=>{const [salt,hash]=encoded.split(':');return timingSafeEqual(scryptSync(password,salt,64),Buffer.from(hash,'hex'));};

export function createApp({customAI=process.env.FRIENDS_CUSTOM_AI==='true',aiPort=process.env.FRIENDS_AI_PORT||8000,production=process.env.NODE_ENV==='production',photoDir,dbPath=join(here,'data',production?'restaurant-live.sqlite':'restaurant.sqlite'),adminPassword=process.env.ADMIN_PASSWORD,staffPassword=process.env.STAFF_PASSWORD,aiKey=process.env.GEMINI_API_KEY,aiModel=process.env.GEMINI_MODEL,aiEnabled=process.env.AI_ENABLED==='true',aiFetcher=fetch}={}) {
  if(!adminPassword||adminPassword.length<12||!staffPassword||staffPassword.length<12)throw Error('Set ADMIN_PASSWORD and STAFF_PASSWORD to different passwords of at least 12 characters.');
  if(adminPassword===staffPassword)throw Error('Use different admin and staff passwords.');
  if(dbPath!==':memory:')mkdirSync(dirname(dbPath),{recursive:true});
  const reserveAi=()=>{
    const daily=Number(process.env.AI_DAILY_REQUESTS||30);if(!Number.isInteger(daily)||daily<=0)return false;
    const day=new Date().toISOString().slice(0,10);return transaction(()=>{db.prepare('INSERT OR IGNORE INTO ai_usage VALUES(?,0)').run(day);const used=db.prepare('SELECT count FROM ai_usage WHERE day=?').get(day).count;if(used>=daily)return false;db.prepare('UPDATE ai_usage SET count=count+1 WHERE day=?').run(day);return true;});
  };
  async function customRequest(route,data,type='application/json') {
    if(!aiEnabled)fail(503,'Restaurant AI is offline.');
    const port=Number(aiPort);
    if(!Number.isInteger(port)||port<1||port>65535)fail(503,'Invalid AI port.');
    if(!reserveAi())fail(429,'Daily AI limit reached.');
    try {
      const response=await aiFetcher('http://127.0.0.1:'+port+route,{
        method:'POST',headers:{'content-type':type},body:data,redirect:'error',signal:AbortSignal.timeout(15000)
      });
      if(response.ok)return await response.json();
      if(response.status===422)return null;
    } catch {}
    fail(503,'Restaurant AI is unavailable. Please try again later.');
  }
  const assistant=createAssistant({key:aiKey,model:aiModel,enabled:aiEnabled,fetcher:aiFetcher,reserve:reserveAi});
  const db=new DatabaseSync(dbPath);db.exec('PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON;');
  db.exec(`CREATE TABLE IF NOT EXISTS migrations(version INTEGER PRIMARY KEY);
  CREATE TABLE IF NOT EXISTS products(id INTEGER PRIMARY KEY,data TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS settings(id INTEGER PRIMARY KEY,data TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS users(username TEXT PRIMARY KEY,role TEXT NOT NULL,password TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS sessions(hash TEXT PRIMARY KEY,username TEXT NOT NULL,expires INTEGER NOT NULL);
  CREATE TABLE IF NOT EXISTS orders(id TEXT PRIMARY KEY,guest_hash TEXT NOT NULL,idem TEXT UNIQUE NOT NULL,payload_hash TEXT NOT NULL,data TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS coupons(code TEXT PRIMARY KEY,data TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS knowledge(id TEXT PRIMARY KEY,title TEXT NOT NULL,body TEXT NOT NULL);
  CREATE TABLE IF NOT EXISTS ai_usage(day TEXT PRIMARY KEY,count INTEGER NOT NULL);
  INSERT OR IGNORE INTO migrations VALUES(1);`);
  const initialSettings=production ? {...defaults,paused:true,deliveryAreas:[],deliveryFee:0,contact:'',policy:'Pickup only. Pay at the restaurant.'} : defaults;
  db.prepare('INSERT OR IGNORE INTO settings VALUES(1,?)').run(JSON.stringify(initialSettings));
  if(!db.prepare('SELECT version FROM migrations WHERE version=2').get()){
    // Rename only the legacy demo default; preserve every other setting/admin name.
    db.exec("BEGIN IMMEDIATE; UPDATE settings SET data=json_set(data,'$.name','Friends Downtown Restaurant') WHERE id=1 AND json_extract(data,'$.name')='Freind Resturent'; INSERT INTO migrations VALUES(2); COMMIT;");
  }
  installCatalog(db);
  for(const [username,role,password] of [['admin','admin',adminPassword],['staff','staff',staffPassword]]){
    const old=db.prepare('SELECT * FROM users WHERE username=?').get(username);
    if(!old||!verify(password,old.password)){db.prepare('INSERT OR REPLACE INTO users VALUES(?,?,?)').run(username,role,hashPassword(password));db.prepare('DELETE FROM sessions WHERE username=?').run(username);}
  }
  if(!production)db.prepare('INSERT OR IGNORE INTO knowledge VALUES(?,?,?)').run('welcome','Restaurant policy',defaults.policy+' Delivery is offered only in Demo Area. Pickup is available.');
  const staffMenu=()=>db.prepare('SELECT data FROM products ORDER BY id').all().map(r=>JSON.parse(r.data)).filter(p=>!p.archived);
  const media=foodMedia(photoDir);const menu=()=>{const photos=media.photos();return staffMenu().map(p=>{const item=customerProduct(p);return photos.has(p.id)?{...item,photoPath:photos.get(p.id)}:item;});};
  const settings=()=>{
    const saved=JSON.parse(db.prepare('SELECT data FROM settings WHERE id=1').get().data);
    return production?{...saved,pickupOnly:true,deliveryAreas:[],deliveryFee:0}:saved;
  };
  const limitMap=new Map();
  const limit=(key,max,window=60000)=>{const now=Date.now();let v=limitMap.get(key);if(!v||v.until<now)v={n:0,until:now+window};if(++v.n>max)fail(429,'Too many requests. Please try again later.');limitMap.set(key,v);if(limitMap.size>10000)for(const[k,v]of limitMap)if(v.until<now)limitMap.delete(k);};
  const auth=(req,roles=['admin','staff'])=>{const value=(req.headers.authorization||'').replace(/^Bearer /,'');const row=db.prepare('SELECT u.role,u.username FROM sessions s JOIN users u ON u.username=s.username WHERE s.hash=? AND s.expires>?').get(digest(value),Date.now());if(!row)fail(401,'Please sign in.');if(!roles.includes(row.role))fail(403,'Access denied.');return row;};
  const orderRow=id=>{const row=db.prepare('SELECT * FROM orders WHERE id=?').get(id);if(!row)fail(404,'Order not found.');return row;};
  const saveOrder=o=>db.prepare('UPDATE orders SET data=? WHERE id=?').run(JSON.stringify(o),o.id);
  const transaction=fn=>{db.exec('BEGIN IMMEDIATE');try{const r=fn();db.exec('COMMIT');return r;}catch(e){db.exec('ROLLBACK');throw e;}};
  async function body(req,maxBytes=65536){let chunks=[],size=0;for await(const c of req){size+=c.length;if(size>maxBytes)fail(413,'Request is too large.');chunks.push(c);}try{return JSON.parse(Buffer.concat(chunks).toString()||'{}');}catch{fail(400,'Invalid JSON.');}}
  const diningRoom=dining(db,{menu,auth,limit,transaction});
  const dineInEnabled=!production||process.env.DINE_IN_ORDERS==='true';
  function acceptingOrders(s){
    const hour=Number(new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Karachi',hour:'2-digit',hourCycle:'h23'}).format(new Date()));
    return !s.paused&&s.openHour<=hour&&hour<s.closeHour;
  }
  function quote(b,req){
    const s=settings();
    if(!acceptingOrders(s))fail(409,'The kitchen is closed for food orders. You can still reserve a table in My Table.');
    if(!['pickup','delivery','dine_in'].includes(b.fulfillment))fail(400,'Choose pickup, delivery, or dine-in.');
    if(b.fulfillment==='delivery'&&s.pickupOnly)fail(400,'Only pickup orders are available for takeout.');
    if(b.fulfillment==='dine_in'&&!dineInEnabled)fail(400,'Dine-in ordering is unavailable.');
    if(b.table!=null&&b.fulfillment!=='dine_in')fail(400,'Table reservations are for dine-in orders.');
    if(b.slotId&&b.fulfillment==='dine_in')fail(400,'Use a table time for dine-in.');
    if(b.fulfillment==='delivery'&&!s.deliveryAreas.includes(b.area))fail(400,'Select a supported delivery area.');
    if(!Array.isArray(b.items)||b.items.length<1||b.items.length>30)fail(400,'Cart must contain 1–30 lines.');
    const all=menu();
    const lines=b.items.map(i=>{const p=all.find(p=>p.id===i.productId);if(!p||!p.available)fail(409,'An item is unavailable. Refresh the menu.');const qty=number(i.quantity,'quantity',1,20);const v=p.variants.find(v=>v.name===i.variant);if(!v)fail(400,'Select a valid size.');if(!Array.isArray(i.addons)||new Set(i.addons).size!==i.addons.length)fail(400,'Invalid add-ons.');const adds=i.addons.map(name=>{const a=p.addons.find(a=>a.name===name);if(!a)fail(400,'Invalid add-on.');return a;});const spice=str(i.spice||'Normal','spice',20);if(!(p.spiceOptions??(p.catalog==='downtown'?['Normal']:['Mild','Normal','Hot'])).includes(spice))fail(400,'Invalid spice.');const instructions=typeof i.instructions==='string'?i.instructions.trim():'';if(instructions.length>300)fail(400,'Instructions too long.');const unitPrice=p.price+v.price+adds.reduce((a,b)=>a+b.price,0);return {...(i.participant?{participant:str(i.participant,'participant',40)}:{}),productId:p.id,name:p.name,quantity:qty,variant:v.name,addons:adds,spice,instructions,unitPrice,total:unitPrice*qty};});
    const subtotal=lines.reduce((n,l)=>n+l.total,0);if(subtotal<s.minimumOrder)fail(400,`Minimum order is PKR ${s.minimumOrder}.`);
    let discount=0,code='';if(b.coupon){code=str(b.coupon,'coupon',30).toUpperCase();const c=db.prepare('SELECT data FROM coupons WHERE code=?').get(code);if(!c)fail(400,'Invalid promotional code.');const p=JSON.parse(c.data);if(Date.parse(p.expires)<Date.now()||p.used>=p.limit)fail(400,'Promotional code has expired or reached its limit.');discount=Math.floor(subtotal*p.percent/100);}
    const delivery=b.fulfillment==='delivery'?s.deliveryFee:0,tax=Math.round((subtotal-discount)*s.taxPercent/100);const slot=diningRoom.pickup(b.slotId,b.fulfillment),table=b.table==null?null:diningRoom.orderTable(b.table,req),scheduled=table??slot,service=s.serviceFee??0;if(scheduled&&b.items.some(i=>{const p=all.find(x=>x.id===i.productId);return !customerProduct(p,new Date(scheduled.start)).available||!customerProduct(p,new Date(Date.parse(scheduled.end)-1)).available;}))fail(409,'A timed dish is unavailable at that time.');const giftNote=b.giftNote?str(b.giftNote,'gift message',180):'';if(giftNote&&!s.giftMessages)fail(409,'Gift messages are not available.');const packaging=b.packaging===true;if(packaging&&!s.packagingLabel)fail(409,'Special packaging is no longer available.');const packagingFee=packaging?(s.packagingFee??0):0;return {slot,table,giftNote,packaging:packaging?s.packagingLabel:null,packagingFee,service,lines,subtotal,discount,delivery,tax,total:subtotal-discount+delivery+tax+service+packagingFee,coupon:code,currency:'PKR'};
  }
  const send=(res,status,data)=>{res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store'});res.end(JSON.stringify(data));};
  const server=http.createServer(async(req,res)=>{
    res.setHeader('X-Content-Type-Options','nosniff');res.setHeader('Referrer-Policy','no-referrer');res.setHeader('Content-Security-Policy',"default-src 'self'; style-src 'self'; script-src 'self'; connect-src 'self'; img-src 'self' data:; frame-ancestors 'none'; base-uri 'none'; form-action 'self'");
    try{
      limit(req.socket.remoteAddress,180);const u=new URL(req.url,'http://local'),path=u.pathname,method=req.method;
      // JSON-only writes and no CORS prevent browser-origin form attacks.
      if(['POST','PUT','PATCH','DELETE'].includes(method)&&!String(req.headers['content-type']).startsWith('application/json'))fail(415,'Use application/json.');
      if(method==='GET'&&media.send(req,res,u))return;
      if(method==='GET'&&['/','/app.js','/style.css','/group.html','/group.js','/dining-admin.js'].includes(path)){const file=path==='/'?'index.html':path.slice(1);res.writeHead(200,{'Content-Type':file.endsWith('.js')?'text/javascript':file.endsWith('.css')?'text/css':'text/html; charset=utf-8'});res.end(readFileSync(join(here,'public',file)));return;}
      const diningResult=await diningRoom.route(req,path,method,()=>body(req));if(diningResult!==undefined)return send(res,200,diningResult);
      if(method==='GET'&&path==='/api/menu')return send(res,200,{products:menu(),settings:settings()});
      if(method==='GET'&&path==='/api/checkout-options'){
        const options=settings();
        const {pickupOnly,deliveryAreas,contact,packagingLabel,packagingFee,giftMessages}=options;
        return send(res,200,{pickupOnly,deliveryAreas,contact,packagingLabel,packagingFee,giftMessages,dineIn:dineInEnabled,orderingOpen:acceptingOrders(options)});
      }
      if(method==='POST'&&path==='/api/login'){limit('login:'+req.socket.remoteAddress,10,15*60000);const b=await body(req);const user=db.prepare('SELECT * FROM users WHERE username=?').get(str(b.username,'username',50));if(typeof b.password!=='string'||b.password.length>200)fail(401,'Invalid credentials.');if(!user||!verify(b.password,user.password))fail(401,'Invalid credentials.');const value=token();db.prepare('INSERT INTO sessions VALUES(?,?,?)').run(digest(value),user.username,Date.now()+8*3600000);return send(res,200,{token:value,role:user.role});}
      if(method==='POST'&&path==='/api/logout'){auth(req);db.prepare('DELETE FROM sessions WHERE hash=?').run(digest((req.headers.authorization||'').replace(/^Bearer /,'')));return send(res,200,{ok:true});}
      if(method==='POST'&&path==='/api/quote')return send(res,200,quote(await body(req),req));
      if(method==='POST'&&path==='/api/orders'){
        const b=await body(req),idem=str(req.headers['idempotency-key'],'idempotency key',100),guest=str(req.headers['x-order-token'],'order token',100);if(!/^[a-f0-9]{64}$/.test(guest))fail(400,'Invalid order token.');const payloadHash=digest(JSON.stringify(b));
        const result=transaction(()=>{const existing=db.prepare('SELECT * FROM orders WHERE idem=?').get(idem);if(existing){if(existing.guest_hash!==digest(guest)||existing.payload_hash!==payloadHash)fail(409,'Checkout key already used.');return JSON.parse(existing.data);}
          const q=quote(b,req);if(b.expectedTotal!==undefined&&b.expectedTotal!==q.total)fail(409,'The total has changed. Review the updated price before confirming.');const customer={name:str(b.name,'name',80),phone:str(b.phone,'phone',25)};if(!/^[+\d\s()-]{7,25}$/.test(customer.phone))fail(400,'Enter a valid phone number.');if(b.fulfillment==='delivery')customer.address=str(b.address,'address',300);
          const id='FR-'+randomBytes(5).toString('hex').toUpperCase();
          if(b.slotId)diningRoom.pickup(b.slotId,b.fulfillment,true);const o={id,branchId:1,createdAt:new Date().toISOString(),status:'placed',eta:null,fulfillment:b.fulfillment,area:b.fulfillment==='delivery'?b.area:null,payment:b.fulfillment==='delivery'?'cash_on_delivery':b.fulfillment==='dine_in'?'pay_at_restaurant':'pay_at_pickup',customer,...q,table:q.table?diningRoom.orderTable(b.table,req,id):null};
          db.prepare('INSERT INTO orders VALUES(?,?,?,?,?)').run(o.id,digest(guest),idem,payloadHash,JSON.stringify(o));if(q.coupon){const p=JSON.parse(db.prepare('SELECT data FROM coupons WHERE code=?').get(q.coupon).data);p.used++;db.prepare('UPDATE coupons SET data=? WHERE code=?').run(JSON.stringify(p),q.coupon);}return o;});return send(res,201,result);
      }
      if(method==='GET'&&/^\/api\/orders\/[^/]+$/.test(path)){const row=orderRow(path.split('/').at(-1));if(!req.headers['x-order-token']||digest(req.headers['x-order-token'])!==row.guest_hash)fail(404,'Order not found.');return send(res,200,JSON.parse(row.data));}
      if(path.startsWith('/api/manage')){
        const user=auth(req);const admin=()=>{if(user.role!=='admin')fail(403,'Administrator access required.');};
        if(method==='GET'&&path==='/api/manage/orders')return send(res,200,db.prepare('SELECT data FROM orders ORDER BY rowid DESC LIMIT 500').all().map(r=>JSON.parse(r.data)));
        if(method==='PATCH'&&/^\/api\/manage\/orders\/[^/]+$/.test(path)){
          const b=await body(req);
          const updated=transaction(()=>{
            const o=JSON.parse(orderRow(path.split('/').at(-1)).data);
            const transitions={placed:['accepted','cancelled'],accepted:['preparing','cancelled'],preparing:['ready','cancelled'],ready:[o.fulfillment==='delivery'?'out_for_delivery':'completed'],out_for_delivery:['completed'],completed:[],cancelled:[]};
            if(b.status){
              if(!transitions[o.status].includes(b.status))fail(409,'Invalid order transition.');
              if(b.status==='cancelled'){
                if(o.status!=='placed')admin();
                if(o.slot)db.prepare('UPDATE dining_slots SET used=max(0,used-1) WHERE id=?').run(o.slot.id);
                if(o.table?.id){diningRoom.cancelOrderTable(o.table.id);o.table.status='cancelled';}
              }
              o.status=b.status;
            }
            if(b.eta!==undefined)o.eta=number(b.eta,'preparation minutes',1,180);
            saveOrder(o);
            return o;
          });
          return send(res,200,updated);
        }
        if(method==='GET'&&path==='/api/manage/products')return send(res,200,{products:staffMenu()});
        if(method==='PATCH'&&/^\/api\/manage\/products\/\d+$/.test(path)){const id=Number(path.split('/').at(-1)),p=staffMenu().find(p=>p.id===id);if(!p)fail(404,'Product not found.');const b=await body(req);if(Object.keys(b).some(k=>k!=='available'))admin();if(b.available!==undefined){if(typeof b.available!=='boolean')fail(400,'Invalid availability.');p.available=b.available;}for(const k of ['description','ingredients','allergens','chefNote','serving','storageGuide','pairing'])if(b[k]!==undefined){if(typeof b[k]!=='string'||b[k].length>500)fail(400,'Invalid menu text.');p[k]=b[k].trim();}
          if(b.collection!==undefined){if(!['','Signature','Seasonal','New arrival','First-time favourites','Tonight’s selection','Something different','At home'].includes(b.collection))fail(400,'Invalid collection.');p.collection=b.collection;}
          if(b.vegetarian!==undefined){if(![true,false,null].includes(b.vegetarian))fail(400,'Invalid vegetarian flag.');p.vegetarian=b.vegetarian;}
          if(b.heat!==undefined){if(!['','Mild','Medium','Hot'].includes(b.heat))fail(400,'Invalid heat.');p.heat=b.heat;}
          if(b.spiceOptions!==undefined){if(!Array.isArray(b.spiceOptions)||!b.spiceOptions.includes('Normal')||b.spiceOptions.some(v=>!['Normal','Mild','Hot'].includes(v)))fail(400,'Invalid preparation choices.');p.spiceOptions=[...new Set(b.spiceOptions)];}
          for(const k of ['variants','addons'])if(b[k]!==undefined){const a=b[k];if(!Array.isArray(a)||a.length>30||(k==='variants'&&!a.length))fail(400,'Invalid options.');const opts=a.map(v=>({name:str(v?.name,'option name',60),price:number(v?.price,'extra price')}));if(new Set(opts.map(v=>v.name.toLowerCase())).size!==opts.length||(k==='variants'&&!opts.some(v=>v.price===0)))fail(400,'Use unique options and one base-price portion.');p[k]=opts;}
          for(const k of ['name','category'])if(b[k]!==undefined)p[k]=str(b[k],k,500);if(b.price!==undefined)p.price=number(b.price,'price');db.prepare('UPDATE products SET data=? WHERE id=?').run(JSON.stringify(p),id);return send(res,200,p);}
        if(method==='PUT'&&path==='/api/manage/settings'){admin();const b=await body(req),s=settings();if(typeof b.paused==='boolean')s.paused=b.paused;if(b.serviceFee!==undefined)s.serviceFee=number(b.serviceFee,'flat service charge');if(b.taxPercent!==undefined){if(!Number.isFinite(b.taxPercent)||b.taxPercent<0||b.taxPercent>100)fail(400,'Invalid tax rate.');s.taxPercent=b.taxPercent;}if(typeof b.giftMessages==='boolean')s.giftMessages=b.giftMessages;if(typeof b.packagingLabel==='string'){if(b.packagingLabel.length>80)fail(400,'Invalid packaging label.');s.packagingLabel=b.packagingLabel.trim();}if(b.packagingFee!==undefined)s.packagingFee=number(b.packagingFee,'packaging charge');for(const k of ['deliveryFee','minimumOrder'])if(b[k]!==undefined)s[k]=number(b[k],k);if(b.openHour!==undefined)s.openHour=number(b.openHour,'opening hour',0,23);if(b.closeHour!==undefined)s.closeHour=number(b.closeHour,'closing hour',1,24);if(s.closeHour<=s.openHour)fail(400,'Closing must follow opening within the same day.');if(b.deliveryAreas!==undefined){if(!Array.isArray(b.deliveryAreas)||b.deliveryAreas.length>20)fail(400,'Invalid delivery areas.');s.deliveryAreas=b.deliveryAreas.map(v=>str(v,'area',80));}for(const k of ['contact','policy'])if(b[k]!==undefined)s[k]=str(b[k],k,1000);if(production&&!s.paused&&!s.contact.trim())fail(400,'Add the pickup address and restaurant contact before opening orders.');db.prepare('UPDATE settings SET data=? WHERE id=1').run(JSON.stringify(s));return send(res,200,settings());}
        if(method==='PUT'&&path==='/api/manage/coupons'){admin();const b=await body(req),code=str(b.code,'code',30).toUpperCase();if(!Number.isFinite(Date.parse(b.expires)))fail(400,'Invalid expiry.');const previous=db.prepare('SELECT data FROM coupons WHERE code=?').get(code),c={percent:number(b.percent,'percent',1,70),limit:number(b.limit,'usage limit',1,10000),expires:b.expires,used:previous?JSON.parse(previous.data).used:0};db.prepare('INSERT OR REPLACE INTO coupons VALUES(?,?)').run(code,JSON.stringify(c));return send(res,200,{code,...c});}
        if(method==='GET'&&path==='/api/manage/knowledge'){admin();return send(res,200,db.prepare('SELECT * FROM knowledge').all());}
        if(method==='POST'&&path==='/api/manage/knowledge'){admin();const b=await body(req);if(db.prepare('SELECT count(*) AS n FROM knowledge').get().n>=30)fail(400,'Maximum 30 sources. Remove one first.');const entry={id:token().slice(0,16),title:str(b.title,'title',100),body:str(b.body,'source text',5000)};if(!publicKnowledge(entry.title+' '+entry.body))fail(400,'Knowledge must contain public restaurant facts, not personal information or secrets.');db.prepare('INSERT INTO knowledge VALUES(?,?,?)').run(entry.id,entry.title,entry.body);return send(res,201,entry);}
        if(method==='PUT'&&path.startsWith('/api/manage/knowledge/')){admin();const id=path.split('/').at(-1),b=await body(req),entry={id,title:str(b.title,'title',100),body:str(b.body,'source text',5000)};if(!publicKnowledge(entry.title+' '+entry.body))fail(400,'Knowledge must contain public restaurant facts, not personal information or secrets.');if(!db.prepare('SELECT id FROM knowledge WHERE id=?').get(id))fail(404,'Source not found.');db.prepare('UPDATE knowledge SET title=?,body=? WHERE id=?').run(entry.title,entry.body,id);return send(res,200,entry);}
        if(method==='DELETE'&&path.startsWith('/api/manage/knowledge/')){admin();db.prepare('DELETE FROM knowledge WHERE id=?').run(path.split('/').at(-1));return send(res,200,{ok:true});}
        if(method==='GET'&&path==='/api/manage/reports'){admin();const all=db.prepare('SELECT data FROM orders').all().map(r=>JSON.parse(r.data)),completed=all.filter(o=>o.status==='completed'),popular={};for(const o of completed)for(const l of o.lines)popular[l.name]=(popular[l.name]||0)+l.quantity;return send(res,200,{orderCount:all.length,completedOrderValue:completed.reduce((s,o)=>s+o.total,0),statusBreakdown:all.reduce((r,o)=>(r[o.status]=(r[o.status]||0)+1,r),{}),popularItems:Object.entries(popular).sort((a,b)=>b[1]-a[1]),definition:'Order value is the sum of completed order totals including delivery and tax, after discounts. It is not profit.'});}
      }
      if(method==='POST'&&(path==='/api/food-photo'||path==='/api/custom/food-photo')){
        if(!customAI&&path.startsWith('/api/custom/'))fail(503,'Custom AI is offline.');
        limit('photo:'+req.socket.remoteAddress,4);
        if(customAI){
          const input=await body(req,805000),jpeg=input?.jpeg;
          if(input?.consent!==true||typeof jpeg!=='string'||jpeg.length>800000||!jpeg.startsWith('/9j/'))fail(400,'Confirm sharing a JPEG.');
          const bytes=Buffer.from(jpeg,'base64');
          if(bytes.toString('base64')!==jpeg||bytes.at(-2)!==255||bytes.at(-1)!==217)fail(400,'Invalid JPEG.');
          const result=await customRequest('/predict-food',bytes,'image/jpeg');
          if(!result)fail(400,'Invalid photo.');
          const profile=result.profile;
          if(result.needs_confirmation!==false||!profile?.name||!Array.isArray(profile.common))
            return send(res,200,{dish:null,ingredients:[],ids:[],needsConfirmation:true});
          const ids=menu().filter(p=>p.available===true&&p.name.toLowerCase()===profile.name.toLowerCase()).map(p=>p.id).slice(0,3);
          return send(res,200,{dish:profile.name,ingredients:profile.common.slice(0,8),ids,notice:profile.notice,estimated:true});
        }
        return send(res,200,await identifyFood({input:await body(req,805000),menu:menu(),key:aiKey,model:aiModel,enabled:aiEnabled,reserve:reserveAi,fetcher:aiFetcher,fail}));
      }
      if(method==='POST'&&(path==='/api/chat'||path==='/api/custom/chat')){
        if(!customAI&&path.startsWith('/api/custom/'))fail(503,'Custom AI is offline.');
        limit('chat:'+req.socket.remoteAddress,10);const b=await body(req),message=str(b.message,'message',600),s=settings(),all=menu(),sources=db.prepare('SELECT * FROM knowledge').all();
        if(customAI){
          if(message.length>500)fail(400,'Question too long.');
          const result=await customRequest('/chat',JSON.stringify({message}));
          if(typeof result?.answer!=='string'||!result.answer.trim())fail(503,'No answer available.');
          return send(res,200,{mode:'custom',answer:result.answer,sources:['Restaurant menu and settings'],notice:'Confirm ingredients with staff.'});
        }
        const answer=await assistant({message,menu:all,settings:s,knowledge:sources,context:b.context});
        return send(res,200,answer);
      }
      fail(404,'Not found.');
    }catch(e){send(res,e.status||500,{error:e.status?e.message:'Server error. Please try again.'});}
  });
  return {server,db,close:()=>{server.close();db.close();}};
}
if(process.argv[1]===fileURLToPath(import.meta.url)){
  const app=createApp();app.server.listen(Number(process.env.PORT||8787),process.env.HOST||'127.0.0.1',()=>console.log(`Friends Downtown Restaurant listening at http://${process.env.HOST||'127.0.0.1'}:${process.env.PORT||8787}`));
}

