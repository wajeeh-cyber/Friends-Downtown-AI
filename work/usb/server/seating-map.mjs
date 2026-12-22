const invalid=message=>{throw Object.assign(new Error(message),{status:400});};
const clean=(s,n)=>typeof s==='string'&&s.trim()&&s.trim().length<=n?s.trim():invalid('Check floor, table and area names.');
export function seatingMap(db){
 db.exec('CREATE TABLE IF NOT EXISTS seating_positions(label TEXT PRIMARY KEY COLLATE NOCASE,floor INTEGER NOT NULL,room TEXT NOT NULL,r INTEGER NOT NULL,c INTEGER NOT NULL, UNIQUE(floor,r,c))');
 function mapTable(b){
 const label=clean(b.label,60),room=clean(b.room,60),floor=b.floor,r=b.row,c=b.col;
 if(!Number.isInteger(floor)||floor<0||floor>9||!Number.isInteger(r)||r<1||r>8||!Number.isInteger(c)||c<1||c>3)invalid('Use floor 0–9, row 1–8 and column 1–3.');
 if(db.prepare('SELECT 1 FROM seating_positions WHERE floor=? AND r=? AND c=? AND label<>?').get(floor,r,c,label))invalid('Another table already occupies that position.');
 db.prepare('INSERT INTO seating_positions VALUES(?,?,?,?,?) ON CONFLICT(label) DO UPDATE SET floor=excluded.floor,room=excluded.room,r=excluded.r,c=excluded.c').run(label,floor,room,r,c);return {ok:true};
 }
 const positions=()=>db.prepare('SELECT label,floor,room,r AS row,c AS col FROM seating_positions ORDER BY floor,r,c').all();
 function view(raw,now=new Date()){
 const date=raw==null?now:new Date(raw);if(!Number.isFinite(date.valueOf())||Math.abs(date-now)>366*86400000)invalid('Invalid seating time.');
 const at=date.toISOString(),stamp=now.toISOString();
 const rows=db.prepare(`SELECT p.label,p.floor,p.room,p.r AS row,p.c AS col,s.id,s.capacity,s.start,s.end,s.used
 FROM seating_positions p LEFT JOIN dining_slots s ON s.kind='table' AND s.label=p.label COLLATE NOCASE AND s.start<=? AND s.end>?
 ORDER BY p.floor,p.r,p.c`).all(at,at);
 const floors=[];for(const x of rows){let f=floors.at(-1);if(f?.level!==x.floor){f={level:x.floor,tables:[]};floors.push(f);}
 const status=!x.id?'unpublished':x.used?'reserved':'open';const canBook=status==='open'&&x.start>stamp;
 f.tables.push({label:x.label,room:x.room,row:x.row,col:x.col,status,capacity:x.capacity,canBook,...(x.id?{start:x.start,end:x.end}:{}),...(canBook?{slotId:x.id}:{})});}
 const upcoming=db.prepare("SELECT DISTINCT s.start FROM dining_slots s JOIN seating_positions p ON p.label=s.label WHERE s.kind='table' AND s.start>? ORDER BY s.start LIMIT 50").all(stamp).map(x=>x.start);
 return {at,updated:stamp,floors,upcoming};}
 return {positions,mapTable,view,remove:label=>{db.prepare('DELETE FROM seating_positions WHERE label=?').run(clean(label,60));return {ok:true};}};
}
