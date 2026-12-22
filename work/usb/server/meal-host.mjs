// Conversation memory contains only validated choices, never a transcript or identity.
const cuisine={burger:/\bburgers?\b/i,pizza:/\bpizzas?\b/i,desi:/\bdesi|karahi|handi/i,bbq:/bbq|barbecue|kabab/i,pasta:/pasta/i,roll:/\brolls?\b/i,shawarma:/shawarma/i,chicken:/chicken/i,beef:/beef/i,mutton:/mutton/i,cheesy:/chees(?:e|y)/i};
const heat={spicy:/spicy|te[ez]+z|zyada mirch|chatpata|ch[ai]tpat/i,mild:/mild|kam mirch|mirch kam|not spicy|non.spicy|no spice/i};
const counts={one:1,ek:1,aik:1,two:2,do:2,teen:3,three:3,four:4,char:4,chaar:4,five:5,paanch:5};
const peoplePattern=/\b(\d+|one|ek|aik|two|do|three|teen|four|char|chaar|five|paanch)\s*(?:log(?:on)?|band[ae]y?|afraad|persons?|people|friends?|dost|adults?|guests?)\b|\b(?:for|family of|party of)\s+(\d+)\b/i;
const weatherWords=/weather|ma?u?som|mausam|mosam|barish|baarish|rain(?:y|ing)?|garm[iy]|sardi|thand/i;
const localHour=new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Karachi',hour:'2-digit',hourCycle:'h23'});
const clockLabel=new Intl.DateTimeFormat('en-GB',{timeZone:'Asia/Karachi',hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
const numberIn=(n,a,b)=>Number.isSafeInteger(n)&&n>=a&&n<=b;
function clean(v) {
  if(!v||v.kind!=='meal')return {};
  return {kind:'meal',budget:numberIn(v.budget,0,100000)?v.budget:null,people:numberIn(v.people,1,20)?v.people:null,
    cuisines:Array.isArray(v.cuisines)?Object.keys(cuisine).filter(x=>v.cuisines.includes(x)):[],heat:['mild','spicy'].includes(v.heat)?v.heat:null,
    mood:['comfort','adventurous','light'].includes(v.mood)?v.mood:null,veg:v.veg===true,side:['drink','fries','none'].includes(v.side)?v.side:null,weather:v.weather===true,
    stated:['rain','hot','cool'].includes(v.stated)?v.stated:null,perHead:v.perHead===true,roman:v.roman===true,
    last:numberIn(v.last,1,99999999)?v.last:null,portion:['regular','small','large','half','full','7"','9"','11"','13"','15"','16"'].includes(v.portion)?v.portion:null};
}
export async function mealHost({message,context,menu,settings,now=new Date(),getWeather=async()=>null}) {
  const m=message.toLowerCase().replace(/(\d),(?=\d{3}\b)/g,'$1');
  const reset=/^(?:new meal|start over|reset|naya package|naya meal)[.! ]*$/i.test(m);
  const old=reset?{}:clean(context);
  const budget=/\b(?:budget(?:\s+(?:is|of|hai|he))?|under|within|below|pkr|rs\.?)\s*[:=]?\s*(\d+)\b|\b(\d+)\s*(?:pkr|rupees|rs\b|rupay|rup[ae]y|mein|me\b|ke andar|ka budget|budget|per (?:person|head))/i.exec(m);
  const party=peoplePattern.exec(m);
  const partyValue=party?.[1]||party?.[2];
  const choices=Object.keys(cuisine).filter(k=>cuisine[k].test(m));
  const mild=heat.mild.test(m),spicy=heat.spicy.test(m);
  const weather=weatherWords.test(m);
  if(weather && /\b(?:on|in|at|for)\s+[a-z]+/i.test(m) && !/\bkahuta\b/i.test(m) &&
     !/\b(?:food|menu|meal|eat|suggest|recommend|package)\b/i.test(m))return null;
  const portion=/\b(regular|small|large|half|full)\b/.exec(m)?.[1]||(/\b(7|9|11|13|15|16)\s*(?:"|inch)/.exec(m)?.[1]||'')+'"';
  const side=/no (?:drink|side)|without (?:drink|side)|drink nahi|sirf main/.test(m)?'none':/drink|beverage/.test(m)?'drink':/fries/.test(m)?'fries':null;
  const change=/another|different|alternative|kuch aur|doosra|dusra|instead|actually|kar do|make it/i.test(m);
  const explicit=/package|build.*meal|meal plan|combo bana|bundle|meal for|suggest.*(?:now|lunch|dinner)|tonight.*(?:special|eat)|special.*(?:now|tonight)|aaj.*(?:special|kha)|is waqt|what.*(?:eat|try).*now/i.test(m);
  const factual=/\b(?:hours?|open|close|fees?|timings?|delivery areas?|policy|parking|ingredients?|allergens?|sizes?|price of|qeemat|keemat)\b/.test(m);
  const bare=old.kind&&/^\d+$/.test(m)?Number(m):null;
  if(!reset&&!explicit&&!weather&&!party&&!(old.kind&&!factual&&(budget||bare!==null||side||choices.length||mild||spicy||change||portion!=='"'||/veg|per head|per person/.test(m)))&&!(budget&&(mild||spicy||side||/\bmeal\b|kya mil|kia mil/.test(m))))return null;
  const roman=/\b(hai|he|kya|kia|ka|ki|ke|mein|banao|bana|chahiye|log|mujhe|aaj|waqt|mosam|mausam|barish|aur|liye|mirch|kar|rupay)\b/.test(m)||old.roman===true;
  const say=(en,ur)=>roman?ur:en;
  const s={...clean({kind:'meal'}),...old,kind:'meal',roman};
  const result=(answer,more={})=>({mode:'planner',notice:say('Friends menu planner · live menu prices','Friends menu planner · menu ki maujooda qeematein'),sources:[],context:s,answer,...more});
  if(/(?:no|without|avoid|free of)\s+(?:meat|nuts?|peanuts?|cheese|dairy|milk|chicken|beef|mutton|gluten|egg)|(?:cheese|doodh|gosht|chicken|beef|anda)\s+(?:nahi|nahin)|\b(?:vegan|lactose|nut.free)\b/i.test(m))
    return result(say('I cannot verify that exclusion from the menu. Please confirm with staff before choosing a dish.','Menu se yeh parhez verify nahi hota. Dish chunne se pehle staff se tasdeeq karein.'));
  if(budget||bare!==null){const n=budget?Number(budget[1]||budget[2]):bare;if(!numberIn(n,0,100000))return result(say('Please give a food budget from PKR 0 to 100,000.','Food budget PKR 0 se 100,000 tak batayein.'));s.budget=n;}
  if(partyValue){const n=counts[partyValue]??Number(partyValue);if(!numberIn(n,1,20))return result(say('I can plan for 1–20 people. For a larger group please ask staff.','Main 1 se 20 logon ke liye plan bana sakta hoon. Bari party ke liye staff se baat karein.'));s.people=n;}
  if(/per (?:head|person)|har (?:bande|shakhs)/.test(m))s.perHead=true;
  else if(budget||/total|kul/.test(m))s.perHead=false;
  if(/comfort|cozy|cosy/.test(m))s.mood='comfort';else if(/adventur|something different/.test(m))s.mood='adventurous';else if(/light|halka/.test(m))s.mood='light';
  if(choices.length)s.cuisines=choices;
  if(/\b(any taste|koi bhi|any cuisine)\b/.test(m)){s.cuisines=[];s.heat=null;s.portion=null;}
  if(mild||spicy)s.heat=mild?'mild':'spicy';
  if(/vegetarian|\bveg\b|sabzi/.test(m))s.veg=true;
  if(side)s.side=side;
  if(portion!=='"')s.portion=portion;
  if(weather)s.weather=true;
  if(/(?:barish|baarish|garmi|sardi|thand)\s+(?:ho rahi|hai|he)|(?:it.s|it is)\s+(?:raining|rainy|hot|cold)/.test(m))
    s.stated=/barish|baarish|rain/.test(m)?'rain':/garmi|hot/.test(m)?'hot':'cool';
  if(reset||(!weather&&!s.people&&s.budget==null&&!s.cuisines.length&&!side&&!/now|waqt|aaj/.test(m)))return result(say('How many people, what total food budget, and what sounds good? For example: 2 people, PKR 1200, spicy burgers.','Kitne log hain, khane ka kul budget kya hai aur kya pasand hai? Misal: 2 log, PKR 1200, spicy burger.'));
  const hour=Number(localHour.format(now)),time=clockLabel.format(now)+' PKT';
  const daypart=hour<6?say('late night','raat'):hour<12?say('morning','subah'):hour<16?say('lunch','dopahar'):hour<19?say('evening','shaam'):say('dinner','raat');
  const sky=s.weather&&!s.stated?await getWeather():null;
  const kind=s.stated||sky?.kind;
  const condition={rain:say('wet weather','barish'),cool:say('cool weather','thanda mausam'),hot:say('hot weather','garmi'),moderate:say('mild weather','motadil mausam')}[kind];
  const weatherNote=!s.weather?'':s.stated?say('Using the weather you described: ','Aap ke bataye hue mausam ke mutabiq: ')+condition+'.':sky?'Kahuta · '+sky.temp+' °C · '+condition+' (Open-Meteo, '+clockLabel.format(new Date(sky.time*1000))+' PKT).':say('Kahuta weather is unavailable; I used local time only.','Kahuta ka mausam nahi mil saka; maine sirf local waqt use kiya.');
  const prefix=[daypart+' · '+time,weatherNote].filter(Boolean).join('\n');
  const closed=settings.paused||hour<settings.openHour||hour>=settings.closeHour;
  const availability=closed?say('Ordering is closed now; this is a menu idea for later.','Abhi ordering band hai; yeh baad ke liye menu ka idea hai.'):'';
  const people=s.people??1,cap=s.budget==null?Infinity:s.budget*(s.perHead?people:1);
  const sideCategory=p=>/drink|fries|sides|dessert|roti|naan|raita|salad|bread/i.test(p.category||'');
  const rows=menu.filter(p=>p.available&&(!p.hoursPKT||(hour>=p.hoursPKT[0]&&hour<p.hoursPKT[1]))&&(!s.veg||p.vegetarian===true)).flatMap(p=>{
    const v=[...(p.variants||[])].filter(v=>numberIn(v.price,0,100000)&&(!s.portion||sideCategory(p)||v.name.toLowerCase()===s.portion)).sort((a,b)=>a.price-b.price)[0];
    return v&&numberIn(p.price,0,100000)?[{p,unit:p.price+v.price,variant:v.name}]:[];
  });
  const terms=x=>[x.p.name,x.p.category,x.p.group].join(' ').toLowerCase();
  const isSide=x=>sideCategory(x.p);
  const eligible=rows.filter(x=>!isSide(x)&&(!s.heat||(x.p.heat?x.p.heat===(s.heat==='spicy'?'Hot':'Mild'):(s.heat==='spicy'?/spicy|hot wings|peri peri|jalapeno/i:/\bmild\b/i).test(x.p.name+' '+(x.p.description||'')))));
  const mains=eligible.filter(x=>s.cuisines.every(k=>cuisine[k].test(terms(x))));
  function score(x){const t=terms(x);return (s.mood==='comfort'&&/handi|pasta|karahi/.test(t)?7:0)+(s.mood==='adventurous'&&x.p.collection==='Something different'?9:0)+(s.mood==='light'&&/roll|grill/.test(t)?5:0)+(x.p.hoursPKT?5:0)+((kind==='cool'||kind==='rain')&&/karahi|handi|pasta/.test(t)?10:0)+(kind==='hot'&&/roll|shawarma/.test(t)?8:0)+(hour>=19&&/bbq|karahi|grill/.test(t)?3:hour<16&&/roll|burger/.test(t)?2:0);}
  const sides=rows.filter(isSide).filter(x=>s.side==='fries'?/fries/i.test(x.p.category):s.side==='drink'||kind==='hot'?/drink/i.test(x.p.category):/drink|fries/i.test(x.p.category)).sort((a,b)=>a.unit-b.unit);
  const withSide=s.side==='fries'||s.side==='drink';
  // For a mixed group, one priced main per person; never infer a pizza's serving count.
  const styles=s.cuisines.filter(k=>['burger','pizza','pasta','roll','shawarma'].includes(k));
  const mixed=styles.length>1&&people>=styles.length;
  const extras=s.cuisines.filter(k=>!styles.includes(k));
  const groups=mixed?styles.map((k,i)=>({qty:Math.floor(people/styles.length)+(i<people%styles.length?1:0),
    pick:eligible.filter(x=>cuisine[k].test(terms(x))&&extras.every(e=>cuisine[e].test(terms(x)))).sort((a,b)=>a.unit-b.unit||score(b)-score(a))[0]})):[];
  const mixCost=mixed&&groups.every(g=>g.pick)?groups.reduce((n,g)=>n+g.qty*g.pick.unit,0):Infinity;
  const feasible=mains.filter(x=>(!withSide||sides.length>0)&&people*(x.unit+(withSide?sides[0].unit:0))<=cap);
  const main=feasible.sort((a,b)=>(change&&a.p.id===s.last?1:0)-(change&&b.p.id===s.last?1:0)||score(b)-score(a)||a.unit-b.unit||a.p.id-b.p.id)[0];
  const mixMin=mixCost+(withSide?people*(sides[0]?.unit??Infinity):0);
  const useMix=mixed&&Number.isFinite(mixMin)&&mixMin<=cap;
  if(!main&&!useMix){const min=Number.isFinite(mixMin)?mixMin:mains.length&&(!withSide||sides.length)?people*(Math.min(...mains.map(x=>x.unit))+(withSide?sides[0].unit:0)):null;
    return result([prefix,availability,min!==null?say('The cheapest matching selection totals ','Sab se sasta matching package ' )+'PKR '+min+say('. Would you like to change the budget or taste?',' ka hai. Budget ya pasand badlein?'):say('I couldn’t verify a match for those choices. Try another taste, or ask staff to confirm dietary details.','In pasandon ka verified match nahi mila. Doosri pasand batayein ya dietary tafseel staff se confirm karein.')].filter(Boolean).join('\n'));}
  const selected=useMix?groups:[{pick:main,qty:people}];
  s.last=selected[0].pick.p.id;
  const mainCost=selected.reduce((n,g)=>n+g.pick.unit*g.qty,0);
  if(s.side!=='none'&&sides.length&&mainCost+people*sides[0].unit<=cap&&(withSide||Number.isFinite(cap)||kind==='hot'))selected.push({pick:sides[0],qty:people});
  const lines=selected.map(({pick:x,qty})=>({productId:x.p.id,name:x.p.name,variant:x.variant,quantity:qty,unit:x.unit,total:qty*x.unit}));
  const total=lines.reduce((n,l)=>n+l.total,0);
  const intro=say('My menu pick for ','Meri menu pick: ')+people+say(people===1?' person':' people',people===1?' shakhs':' log')+(s.budget==null?'':' · '+say('food budget ','khane ka budget ')+'PKR '+cap)+'.';
  const onlyMatch=change&&!useMix&&old.last===main?.p.id?say('This is still my only matching main within those choices.','In sharton mein yahi main dish match karti hai.'):'';
  const answer=[prefix,availability,intro,onlyMatch,...lines.map(l=>l.quantity+' × '+l.name+' ('+l.variant+') · PKR '+l.total),
    say('Food total: ','Khane ka total: ')+'PKR '+total+(Number.isFinite(cap)?' · '+say('left: ','baqi: ')+'PKR '+(cap-total):''),
    say('Choose these items in Menu to review the final total.','Final total dekhne ke liye Menu se yeh items chun lein.')].filter(Boolean).join('\n');
  return result(answer,{package:{people,lines,total,budget:Number.isFinite(cap)?cap:null},sources:sky?['Open-Meteo · open-meteo.com (CC BY 4.0)']:[]});
}
