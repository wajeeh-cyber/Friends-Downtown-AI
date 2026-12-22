import catalog from './catalog.json' with {type:'json'};
import {isDeepStrictEqual} from 'node:util';
import {products as demoProducts} from '../seed.mjs';

export function installCatalog(db) {
  if (db.prepare('SELECT 1 FROM migrations WHERE version=3').get()) return;
  db.exec('BEGIN IMMEDIATE');
  try {
    for (const demo of demoProducts) {
      const row=db.prepare('SELECT data FROM products WHERE id=?').get(demo.id);
      if (row && isDeepStrictEqual(JSON.parse(row.data),demo)) {
        db.prepare("UPDATE products SET data=json_set(data,'$.archived',1) WHERE id=?").run(demo.id);
      }
    }
    const insert=db.prepare('INSERT INTO products(id,data) VALUES(?,?)');
    for (const {id,group,category,name,portions,description='',hoursPKT} of catalog) {
      const price=Math.min(...Object.values(portions));
      const variants=Object.entries(portions).map(([name,total])=>({name,price:total-price}));
      insert.run(id,JSON.stringify({id,group,category,name,description,price,variants,hoursPKT,available:true,addons:[],ingredients:'',allergens:'',vegetarian:null,icon:'',catalog:'downtown'}));
    }
    db.exec('INSERT INTO migrations VALUES(3); COMMIT');
  } catch (error) {db.exec('ROLLBACK');throw error;}
}
const clock=new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Karachi',hour:'2-digit',hourCycle:'h23'});
export function customerProduct(product,now=new Date()) {
  if (!product.hoursPKT) return product;
  const [start,end]=product.hoursPKT,hour=Number(clock.format(now));
  return {...product,available:product.available && hour>=start && hour<end,
    windowLabel:`${start===21?'9 pm':'4 pm'} – ${end===24?'midnight':'7 pm'} PKT`};
}
