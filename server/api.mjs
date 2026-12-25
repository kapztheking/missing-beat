import {createServer} from 'node:http';
import {randomUUID,randomInt,createHash} from 'node:crypto';
import {Profiles} from './profiles.mjs';
import {Match} from './engine.mjs';
import {PartyHub} from './party.mjs';
import {attachPartySocket} from './ws.mjs';
import {readFileSync} from 'node:fs';
const catalog=JSON.parse(readFileSync(new URL('./songs.json',import.meta.url)));
export function createGameServer({now=Date.now,profileFile=null,songs=null,partyOptions={}}={}){
 const deck=songs??catalog;
 const rooms=new Map(), queue=new Map();
 const day=()=>new Date(now()).toISOString().slice(0,10);
 const dailyDeck=()=>[...deck].sort((a,b)=>createHash("sha256").update(day()+a.artist+a.clue+a.answer).digest("hex").localeCompare(createHash("sha256").update(day()+b.artist+b.clue+b.answer).digest("hex"))).slice(0,10);
 const profiles=new Profiles(profileFile);
 const runs=profiles.data.daily ??= {};
 const settle=(id,r)=>{if(r.match?.winner!=null){profiles.record(id,r.players,r.match.winner,r.match.scores,r.ranked===true);for(const p of r.players)if(queue.get(p)?.result?.id===id)queue.delete(p);}};
 const hub=new PartyHub({now,songs:deck,...partyOptions});
 const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'Authorization, Content-Type','Access-Control-Allow-Methods':'GET,POST,OPTIONS'};
 const server=createServer(async(req,res)=>{
 const send=(status,data)=>{res.writeHead(status,{'Content-Type':'application/json','Cache-Control':'no-store',...cors});res.end(JSON.stringify(data));};
 try{
 const path=new URL(req.url,'http://localhost').pathname;
 if(req.method==='OPTIONS'){res.writeHead(204,cors);res.end();return;}
 let body={};if(req.method==='POST'){let raw='';for await(const chunk of req){raw+=chunk;if(raw.length>4096){send(413,{error:'Too large'});return;}}try{body=JSON.parse(raw||'{}');}catch{return send(400,{error:'Invalid JSON'});}if(!body||typeof body!=='object'||Array.isArray(body))return send(400,{error:'Invalid body'});}
 const identity=profiles.auth(req.headers.authorization?.replace(/^Bearer /,''));
 if(req.method==='POST'&&path==='/profiles'){try{return send(201,profiles.create(body.name));}catch(e){return send(400,{error:e.message});}}
 if(req.method==='POST'&&path==='/account/delete'){if(!identity)return send(401,{error:'Unauthorized'});if(body.confirm!==true)return send(400,{error:'Confirmation required'});queue.delete(identity);for(const [id,r] of rooms)if(r.players.includes(identity))rooms.delete(id);profiles.remove(identity);return send(200,{deleted:true});}
 if(req.method==='GET'&&path==='/health')return send(200,{status:'ok',partyRooms:hub.roomCount()});
 if(req.method==='GET'&&path==='/leaderboard')return send(200,{players:profiles.leaderboard()});
 if(req.method==='GET'&&path==='/me')return identity?send(200,{profile:profiles.view(identity),history:profiles.history(identity)}):send(401,{error:'Unauthorized'});
 if(path==='/matchmaking'&&req.method==='POST'){
 if(!identity)return send(401,{error:'Register first'});
 for(const [key,v] of queue)if(now()-v.created>120000)queue.delete(key);
 if(body.cancel){const old=queue.get(identity);if(old?.result)return send(409,{error:'Match already assigned'});queue.delete(identity);return send(200,{cancelled:true});}
 const existing=queue.get(identity);if(existing?.result)return send(200,existing.result);
 const opponent=[...queue.entries()].find(([key,v])=>key!==identity&&!v.result);
 if(!opponent){queue.set(identity,{created:now()});return send(200,{waiting:true});}
 const [other,entry]=opponent,id=randomUUID(),tokens=[randomUUID(),randomUUID()];
 const shuffled=[...deck];for(let i=shuffled.length-1;i>0;i--){const j=randomInt(i+1);[shuffled[i],shuffled[j]]=[shuffled[j],shuffled[i]];}
 rooms.set(id,{players:[other,identity],tokens,created:now(),match:new Match(shuffled,now()),revision:0,ranked:true});
 entry.result={id,token:tokens[0],player:0};entry.created=now();const result={id,token:tokens[1],player:1};queue.set(identity,{created:now(),result});return send(200,result);
 }
 if(path==='/daily'&&req.method==='GET'){
 if(!identity)return send(401,{error:'Register first'});const key=identity+day();let run=runs[key];if(!run){run={index:0,score:0};runs[key]=run;profiles.save();}const q=dailyDeck()[run.index];return send(200,{day:day(),index:run.index,score:run.score,question:q?{clue:q.clue,artist:q.artist,category:q.category}:null});}
 if(path==='/daily'&&req.method==='POST'){
 if(!identity)return send(401,{error:'Register first'});const run=runs[identity+day()];if(!run||run.index>=10||body.index!==run.index||typeof body.answer!=='string')return send(409,{error:'Invalid or repeated attempt'});const q=dailyDeck()[run.index];const correct=body.answer.trim().toLowerCase()===q.answer.toLowerCase();if(correct)run.score++;run.index++;profiles.save();return send(200,{correct,score:run.score,index:run.index});}
 if(req.method==='POST'&&path==='/rooms'){
 for(const [id,r] of rooms)if(now()-r.created>3600000)rooms.delete(id);
 if(rooms.size>=1000)return send(503,{error:'Capacity reached'});
 const id=randomUUID(),token=randomUUID();rooms.set(id,{players:[identity],tokens:[token],created:now(),match:null,revision:0});return send(201,{id,token,player:0});}
 const route=path.match(/^\/rooms\/([a-f0-9-]+)(?:\/(join|act))?$/);if(!route)return send(404,{error:'Not found'});
 const r=rooms.get(route[1]);if(!r||now()-r.created>3600000)return send(404,{error:'Room expired or missing'});
 if(req.method==='POST'&&route[2]==='join'){if(r.tokens.length!==1)return send(409,{error:'Room full'});if(identity&&r.players[0]===identity)return send(409,{error:'Cannot play yourself'});const token=randomUUID();r.players.push(identity);r.tokens.push(token);const shuffled=[...deck];for(let i=shuffled.length-1;i>0;i--){const j=randomInt(i+1);[shuffled[i],shuffled[j]]=[shuffled[j],shuffled[i]];}r.match=new Match(shuffled,now());return send(200,{id:route[1],token,player:1});}
 const player=r.tokens.indexOf(req.headers.authorization?.replace(/^Bearer /,''));if(player<0)return send(401,{error:'Unauthorized'});
 if(req.method==='GET'&&!route[2]){const view=r.match?.view(now());settle(route[1],r);return send(200,view?{...view,revision:r.revision}:{waiting:true});}
 if(req.method==='POST'&&route[2]==='act'){
 if(!r.match)return send(409,{error:'Waiting for opponent'});
 if(body.revision!==r.revision)return send(409,{error:'Stale action'});
 if(!['answer','pass'].includes(body.action)||(body.action==='answer'&&(typeof body.value!=='string'||body.value.length>100)))return send(400,{error:'Invalid action'});
 if(!r.match.act(player,body.action,body.value,now()))return send(409,{error:'Action rejected'});r.revision++;const view=r.match.view(now());settle(route[1],r);return send(200,{...view,revision:r.revision});}
 return send(405,{error:'Method not allowed'});
 }catch{return send(500,{error:'Server error'});}
 });
 attachPartySocket(server,'/party',(ws)=>hub.attach(ws));
 const timer=setInterval(()=>hub.tick(),200);
 timer.unref();
 server.party=hub;
 server.on('close',()=>clearInterval(timer));
 return server;
}
if(process.argv[1]&&new URL(import.meta.url).pathname===process.argv[1])createGameServer({profileFile:process.env.PROFILE_FILE||'profiles.json'}).listen(Number(process.env.PORT||8080),'0.0.0.0');
