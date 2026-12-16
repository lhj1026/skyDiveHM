import assert from 'node:assert/strict';
import {score} from './score.mjs';
const frames=[{index:0,id:'12345',ts:900,cell:3,ack:1002},{index:1,id:'43210',ts:1100,cell:1,ack:1170}];
const active={time:1000,created:1050,first:1220,index:0,audio:50,ack:0};
function test(id,cell){
  return score(frames,active,{name:'tap',arguments:JSON.stringify({frame_id:id,cell})},1300,65,2);
}
assert.deepEqual(test(43210,1),{id:43210,cell:1,valid:true,requestIndex:0,firstMs:220,requestMs:300,ageMs:200,afterRequest:true,afterCreated:true,sentDuring:1,acksDuring:2,newFramesAckedDuring:1,audioMsDuring:300});
assert.equal(test(12345,3).afterRequest,false);
assert.equal(test(43210,2).valid,false);
assert.equal(test(99999,1).valid,false);
assert.equal(score(frames,active,{name:'tap',arguments:'{'},1300,65,2).valid,false);
console.log('Timing and frame attribution tests passed');
