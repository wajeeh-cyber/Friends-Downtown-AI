// University demo: only the fixed town location is used. Never request a guest's GPS.
const url='https://api.open-meteo.com/v1/forecast?latitude=33.59&longitude=73.39&current=temperature_2m,precipitation,weather_code&timeformat=unixtime';
export function branchWeather({fetcher=fetch,clock=Date.now,enabled=true}={}) {
  let until=0,cached=null,pending;
  return async () => {
    if(!enabled)return null;
    if(clock()<until)return cached;
    if(pending)return pending;
    pending=(async()=>{
      try {
        const r=await fetcher(url,{signal:AbortSignal.timeout(3000)});
        if(!r.ok)throw Error();
        const c=(await r.json()).current;
        if(!Number.isFinite(c?.temperature_2m)||!Number.isFinite(c.precipitation)||!Number.isInteger(c.weather_code)||!Number.isFinite(c.time)||Math.abs(clock()-c.time*1000)>3600000)throw Error();
        const temp=Math.round(c.temperature_2m);
        cached={temp,kind:c.precipitation>0||c.weather_code>=51?'rain':temp>=28?'hot':temp<=18?'cool':'moderate',time:c.time};
        until=clock()+900000;
      } catch {cached=null;until=clock()+60000;}
      return cached;
    })().finally(()=>{pending=null;});
    return pending;
  };
}
