import {score} from './score.mjs';
import {spawn} from 'node:child_process';
import {createInterface} from 'node:readline';
import {writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
const [mode,source,n]=process.argv.slice(2), live=mode==='live', seconds=Number(n);
const demand=process.argv[5]==='demand';
let captured=0;
const model='gpt-realtime-2.1', key=process.env.OPENAI_API_KEY;
if(live && !key){console.error('Missing OPENAI_API_KEY. ChatGPT Pro does not include API billing.');process.exit(1);}
if(!['local','live'].includes(mode)||!['mic','speech'].includes(source)||!(seconds>=3&&seconds<=30))throw Error('Use run.ps1');
const frames=[], actions=[], acks=new Set(), commits=new Set();
let ws, child, started, ended, finished=false, audio=0, pending=0, committed=0,peak=0,bytes=0, active, last=0, requests=0, done=0, dropped=0, usage=0;
const now=Date.now;
function stats(a){
  if(!a.length)return null;
  a.sort((x,y)=>x-y);
  return {n:a.length,p50:a[Math.ceil(a.length*.5)-1],p95:a[Math.ceil(a.length*.95)-1],max:a.at(-1)};
}
function finish(error){
  if(finished)return;
  finished=true;
  if(child && child.exitCode===null)child.kill();
  if(ws)ws.close();
  const elapsed=frames.length>1?frames.at(-1).ts-frames[0].ts:0;
  const valid=actions.filter(x=>x.valid);
  const report={mode,source,model:live?model:null,error:error||null,seconds,
    captured,selection:demand?'demand':'all',skipped:captured-frames.length,
    frames:frames.length,fps:elapsed?+((frames.length-1)*1000/elapsed).toFixed(2):0,
    frameIntervalMs:stats(frames.slice(1).map((f,i)=>f.ts-frames[i].ts)),
    captureToClientMs:stats(frames.map(f=>f.sent-f.ts)),
    audioMs:audio*20,peakPCM:peak,serializedBytes:bytes,dropped,
    realtime:live?{imageAcks:acks.size,audioCommitAcks:commits.size,committedMs:committed*20,
      requests,done,usageTotalTokens:usage,actions:actions.length,valid:valid.length,
      validPostRequest:valid.filter(x=>x.afterRequest).length,
      validPostResponseCreated:valid.filter(x=>x.afterCreated).length,
      requestToFirstArgsMs:stats(actions.map(x=>x.firstMs).filter(Number.isFinite)),
      requestToActionMs:stats(actions.map(x=>x.requestMs)),
      validImageToActionMs:stats(valid.map(x=>x.ageMs))}:null};
  console.log(JSON.stringify(report,null,2));
  writeFileSync(mode+(demand?'-demand':'')+'-result.json',JSON.stringify({report,frames,actions},null,2));
  if(error)process.exitCode=1;
  setTimeout(()=>process.exit(process.exitCode||0),250).unref();
}
function send(o){
  const s=JSON.stringify(o);bytes+=Buffer.byteLength(s);
  if(live)ws.send(s);
}
function start(){
  if(started||finished)return;
  started=now();
  const env={...process.env};delete env.OPENAI_API_KEY;
  child=spawn(fileURLToPath(new URL('./Source.exe',import.meta.url)),[source,n],{env,stdio:['ignore','pipe','inherit']});
  child.on('error',e=>finish(e.message));
  createInterface({input:child.stdout}).on('line',line=>{
    if(finished)return;
    if(live&&ws.readyState!==1)return finish('WebSocket disconnected');
    if(ws?.bufferedAmount>1024*1024)return finish('WebSocket backlog > 1 MiB');
    const parts=line.split(' ');
    if(parts[0]==='A'){
      const buf=Buffer.from(parts[1],'base64');
      for(let i=0;i<buf.length;i+=2)peak=Math.max(peak,Math.abs(buf.readInt16LE(i)));
      send({type:'input_audio_buffer.append',audio:parts[1]});audio++;
      if(++pending===25){
        send({type:'input_audio_buffer.commit'});committed+=pending;pending=0;
      }
    }else if(parts[0]==='V'){
      const [,ts,id,cell,jpeg]=parts;
      if(now()-Number(ts)>150){dropped++;return;}
      captured++;
      // Keep capture and audio running. Never enqueue old pictures behind inference.
      const ready=committed>0 && !active && now()-last>=1000;
      if(demand && !ready)return;
      const f={ts:+ts,id,cell:+cell,sent:now(),index:frames.length};
      frames.push(f);
      send({type:'conversation.item.create',item:{id:'img_'+f.index,type:'message',role:'user',
        content:[{type:'input_image',image_url:'data:image/jpeg;base64,'+jpeg}]}});
      if(!live && demand)last=now();
      if(live && ready){
        last=now();requests++;
        active={time:last,index:f.index,audio,ack:acks.size};
        send({type:'response.create'});
      }
    }
  });
  child.on('close',code=>{
    ended=true;
    if(code!==0||captured<seconds*9||!frames.length||audio<seconds*45)return finish('Capture interrupted or below target');
    if(!live)return finish();
    setTimeout(()=>finish(active?'Final response timed out':!actions.length?'No tool call received':null),active?8000:1000);
  });
}
function receive(e){
  if(finished)return;
  const t=now();
  switch(e.type){
    case 'error':return finish(e.error.code+' '+e.error.message);
    case 'session.updated':return start();
    case 'conversation.item.created':
    case 'conversation.item.added':
    case 'conversation.item.done':
      if(e.item?.id?.startsWith('img_')){
        const f=frames[Number(e.item.id.slice(4))];
        if(f){acks.add(f.id);f.ack??=t;}
      }
      break;
    case 'input_audio_buffer.committed':commits.add(e.item_id);break;
    case 'response.created':
      if(active)active.created=t;
      break;
    case 'response.output_item.added': if(active)active.tool=e.item?.name;break;
    case 'response.function_call_arguments.delta':
      if(active)active.first??=t;
      break;
    case 'response.function_call_arguments.done':{
      if(!active)break;
      const r=score(frames,active,{...e,name:e.name??active.tool},t,audio,acks.size);
      actions.push(r); console.log(r);
      if(e.call_id)send({type:'conversation.item.create',item:{type:'function_call_output',call_id:e.call_id,output:'Dry run only. No tap executed.'}});
      break;
    }
    case 'response.done':
      done++;usage+=e.response.usage?.total_tokens||0;
      active=null;
      if(e.response.status!=='completed')return finish(JSON.stringify(e.response.status_details)||e.response.status);
      if(ended)setTimeout(()=>finish(actions.length?null:'No tool call received'),500);
  }
}
setTimeout(()=>finish('Timeout'),(seconds+30)*1000).unref();
process.on('SIGINT',()=>finish('Stopped'));
if(!live)start();
else{
  ws=new WebSocket('wss://api.openai.com/v1/realtime?model='+model,{headers:{Authorization:'Bearer '+key}});
  ws.onopen=()=>send({type:'session.update',session:{type:'realtime',output_modalities:['text'],
    instructions:'For each request call tap exactly once for the most recent visible image. Read the 5 digit ID at top and the number inside the green square. Never use an older image. No prose.',
    audio:{input:{format:{type:'audio/pcm',rate:24000},turn_detection:null}},
    tools:[{type:'function',name:'tap',description:'Report a simulated tap on the green cell.',
      parameters:{type:'object',properties:{frame_id:{type:'integer'},cell:{type:'integer',enum:[1,2,3,4]}},required:['frame_id','cell'],additionalProperties:false}}],
    tool_choice:'required'}});
  ws.onmessage=e=>receive(JSON.parse(e.data));
  ws.onerror=e=>finish('WebSocket: '+e.message);
  ws.onclose=e=>finish('Closed '+e.code);
}

