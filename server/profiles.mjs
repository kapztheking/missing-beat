import {randomUUID,createHash} from 'node:crypto';
import {readFileSync,writeFileSync,renameSync} from 'node:fs';
const hash=t=>createHash('sha256').update(t).digest('hex');
export class Profiles {
 constructor(file=null){this.file=file;this.data={players:{},matches:{}};if(file){try{this.data=JSON.parse(readFileSync(file,'utf8'));}catch(e){if(e.code!=='ENOENT')throw e;}}}
 save(){if(this.file){writeFileSync(this.file+'.tmp',JSON.stringify(this.data),{mode:0o600});renameSync(this.file+'.tmp',this.file);}}
 create(name){if(typeof name!=='string'||! /^[\p{L}\p{N} _-]{3,24}$/u.test(name.trim()))throw Error('Name must be 3–24 letters, numbers or spaces');const id=randomUUID(),token=randomUUID();this.data.players[id]={id,name:name.trim(),secret:hash(token),wins:0,losses:0,xp:0};this.save();return {token,profile:this.view(id)};}
 auth(token){if(typeof token!=='string')return null;const h=hash(token);return Object.values(this.data.players).find(p=>p.secret===h)?.id??null;}
 view(id){const p=this.data.players[id];if(!p)return null;const {secret,...v}=p;return {...v,division:p.xp>=5000?'Diamond':p.xp>=2500?'Platinum':p.xp>=1000?'Gold':p.xp>=300?'Silver':'Bronze'};}
 leaderboard(){return Object.keys(this.data.players).map(id=>this.view(id)).sort((a,b)=>b.xp-a.xp||b.wins-a.wins||a.id.localeCompare(b.id)).slice(0,100);}
 record(id,players,winner,scores,ranked=true){if(this.data.matches[id]||players.length!==2||!players.every(p=>this.data.players[p])||players[0]===players[1])return false;this.data.matches[id]={id,players,winner,ranked,scores:[...scores]};if(ranked)players.forEach((p,i)=>{const x=this.data.players[p];if(i===winner){x.wins++;x.xp+=100;}else{x.losses++;x.xp+=25;}});this.save();return true;}
 remove(id){if(!this.data.players[id])return false;delete this.data.players[id];for(const [k,m] of Object.entries(this.data.matches))if(m.players.includes(id))delete this.data.matches[k];for(const k of Object.keys(this.data.daily??{}))if(k.startsWith(id))delete this.data.daily[k];this.save();return true;}
 history(id){return Object.values(this.data.matches).filter(m=>m.players.includes(id)).reverse().slice(0,50);}
}
