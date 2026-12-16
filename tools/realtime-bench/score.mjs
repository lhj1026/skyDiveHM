export function score(frames, active, e, t, audio, ackCount) {
  let arg={};
  try { arg=JSON.parse(e.arguments)||{}; } catch {}
  const f=frames.find(x=>x.id===String(arg.frame_id));
  const valid=!!f && e.name==='tap' && f.cell===arg.cell;
  return {id:arg.frame_id,cell:arg.cell,valid,requestIndex:active.index,
    firstMs:active.first?active.first-active.time:null,requestMs:t-active.time,
    ageMs:f?t-f.ts:null,afterRequest:!!f&&f.index>active.index,
    afterCreated:!!f&&!!active.created&&f.ts>active.created,
    sentDuring:frames.length-1-active.index,acksDuring:ackCount-active.ack,
    newFramesAckedDuring:frames.slice(active.index+1).filter(x=>x.ack<=t).length,
    audioMsDuring:(audio-active.audio)*20};
}
