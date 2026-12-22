import {readFileSync,readdirSync,statSync,createReadStream} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
export function localStoragePaths(){try{return JSON.parse(readFileSync(new URL('../config/local-storage.json',import.meta.url),'utf8'));}catch(e){if(e.code==='ENOENT')return {};throw e;}}
const version=s=>Math.round(s.mtimeMs).toString(36)+'-'+s.size.toString(36);
export function foodMedia(dir=localStoragePaths().photoDir??fileURLToPath(new URL('./public/food/',import.meta.url))){
 let until=0,index=new Map();
 function photos(){if(Date.now()<until)return index;const next=new Map();let files;try{files=readdirSync(dir,{withFileTypes:true});}catch(e){if(e.code!=='ENOENT')throw e;files=[];}
 for(const f of files){if(!f.isFile()||!/^\d+\.jpg$/.test(f.name))continue;const s=statSync(join(dir,f.name),{throwIfNoEntry:false});if(s?.isFile())next.set(Number.parseInt(f.name),'/food/'+f.name+'?v='+version(s));}
 index=next;until=Date.now()+5000;return index;}
 function send(req,res,url){const name=/^\/food\/(\d+\.jpg)$/.exec(url.pathname)?.[1];if(!name)return false;
 const file=join(dir,name),s=statSync(file,{throwIfNoEntry:false});if(!s?.isFile()){res.writeHead(404);res.end();return true;}
 const v=version(s),key=url.searchParams.get('v');if(key&&key!==v){res.writeHead(404,{'Cache-Control':'no-store'});res.end();return true;}
 const etag='"'+v+'"';res.setHeader('ETag',etag);res.setHeader('Cache-Control',key?'public, max-age=31536000, immutable':'no-cache');
 if(req.headers['if-none-match']===etag){res.writeHead(304);res.end();return true;}
 res.writeHead(200,{'Content-Type':'image/jpeg','Content-Length':s.size});const stream=createReadStream(file);stream.on('error',()=>res.destroy());res.on('close',()=>stream.destroy());stream.pipe(res);return true;}
 return {photos,send};
}
