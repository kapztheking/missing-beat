import {test} from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';
const songs=JSON.parse(readFileSync(new URL('./songs.json',import.meta.url)));
test('catalogue has unique playable puzzles',()=>{assert.ok(songs.length>=100);const seen=new Set();for(const s of songs){assert.match(s.answer,/^[a-z]+$/i);assert.equal(s.clue.split('___').length,2);assert.ok(s.artist&&s.category);const k=s.artist+'|'+s.clue;assert.ok(!seen.has(k));seen.add(k);}});
