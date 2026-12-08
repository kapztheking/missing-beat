import {test} from 'node:test';import assert from 'node:assert/strict';import {Match} from './engine.mjs';
const deck=[{clue:'Sweet ___',artist:'Neil Diamond',answer:'Caroline'},{clue:'Purple ___',artist:'Prince',answer:'Rain'}];
test('correct answer switches clock and hides answer',()=>{const m=new Match(deck);assert.equal(m.act(0,'answer',' caroline ',1000),true);assert.equal(m.active,1);assert.deepEqual(m.view(2000).clocks,[44000,44000]);assert.equal(m.view(2000).question.answer,undefined);});
test('out of turn rejected',()=>{const m=new Match(deck);assert.equal(m.act(1,'answer','Caroline',100),false);assert.equal(m.index,0);});
test('pass and wrong answer penalized',()=>{const m=new Match(deck);m.act(0,'pass','',1000);m.act(0,'answer','wrong',2000);assert.equal(m.clocks[0],35000);assert.equal(m.active,0);});
test('timeout cannot be reversed',()=>{const m=new Match(deck);assert.equal(m.act(0,'answer','Caroline',45000),false);assert.equal(m.winner,1);});
