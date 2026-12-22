import {createApp} from './server/app.mjs';
import {randomUUID} from 'node:crypto';
const app=createApp({dbPath:':memory:',adminPassword:randomUUID(),staffPassword:randomUUID(),customAI:true,aiEnabled:true});
app.server.listen(0,'127.0.0.1',()=>console.log(app.server.address().port));


