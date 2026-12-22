import re, joblib, json
from pathlib import Path

def load(directory):
    folder=Path(directory)
    model=joblib.load(folder/'intent.joblib')
    dishes=json.loads((folder.parent/'Phase6'/'ingredients.json').read_text())['dishes']
    def reply(question, payload):
        q=' '.join(re.findall('[a-z0-9]+',question.lower()))
        ur=bool(re.search(r'\b(kab|kal|kya|kia|he|hai|hain|baje|kitne|kitny|milta|mein|ki|ka|ke|se|do bhai|batao|krdo|muje|mujhe|dikhao|bhai|kahan|band|khula|bhejo|milega)\b',q))
        def say(en,ru):return ru if ur else en
        unknown=say('Please confirm with the restaurant.','Restaurant se confirm kar lein.')
        clarify=say('Please ask about one restaurant topic or name a dish.','Ek sawal ya dish ka naam bata dein.')
        if re.search(r'\b(allerg\w*|gluten|anaphylaxis|nut free|safe)\b',q):return say('I cannot verify allergens. Please check with the kitchen.','Allergy ke liye kitchen se ingredients confirm karein.')
        if q in ('hi','hello','salam','assalam o alaikum'):return say('Hello! Ask about our menu or hours.','Salam! Menu ya timings ka pooch sakte hain.') if q in ('hi','hello') else 'Wa alaikum salam! Menu ya timings ka pooch sakte hain.'
        scores=model.decision_function([q])[0]; a,b=scores.argsort()[-2:];intent=model.classes_[b]
        if scores[b]<-0.25 or scores[b]-scores[a]<0.12:return clarify
        st=payload.get('settings') or {};items=payload.get('products') or []
        if intent=='hours':
            h,j=st.get('openHour'),st.get('closeHour')
            if not (type(h)==int and type(j)==int and 0<=h<24 and 0<=j<=24 and h!=j):return unknown
            msg=say('Restaurant hours','Restaurant ki timing')+f' {h:02}:00–{j:02}:00 PKT.'
            if st.get('paused'):msg+=say(' Ordering is paused.',' Abhi orders band hain.')
            return msg
        if intent in ('fee','areas') and st.get('pickupOnly'):return say('Delivery is unavailable. Pickup only.','Delivery nahi hai. Sirf pickup hai.')
        if intent in ('fee','minimum'):
            v=st.get('deliveryFee' if intent=='fee' else 'minimumOrder')
            if not isinstance(v,(float,int)):return unknown
            return ('Delivery fee ' if intent=='fee' else 'Minimum order ')+str(st.get('currency','PKR'))+' '+str(v)
        if intent=='areas':return ', '.join(x for x in st.get('deliveryAreas',[]) if 'demo' not in x.lower()) or unknown
        if intent in ('payment','contact','location'):
            val=st.get({'payment':'policy','contact':'contact','location':'address'}[intent])
            return val if val and 'demo' not in val.lower() else unknown
        if intent=='pickup':return say('Pickup only.','Sirf pickup hai.') if st.get('pickupOnly') else unknown
        if intent in ('menu','deals'):
            names=[p.get('category') if intent=='menu' else p.get('name') for p in items if p.get('available') and (intent=='menu' or 'deal' in str(p.get('name','')).lower())]
            return ', '.join(dict.fromkeys(filter(None,names))) or unknown
        def match(x):return ' '+x.lower().replace('_',' ')+' ' in ' '+q+' '
        if intent=='ingredients':
            matches=[v for k,v in dishes.items() if match(k)]
            if len(matches)!=1:return clarify
            return say('Possible ingredients only — ','Mumkin ingredients — ')+', '.join(matches[0]['common'])+'. '+unknown
        hits=[p for p in items if p.get('name') and match(p['name'])]
        if len(hits)!=1:return say('Please give the exact menu name.','Menu wala poora naam bata dein.')
        item=hits[0]
        if item.get('available') is False:return say('Currently unavailable.','Abhi available nahi hai.')
        if item.get('available') is not True:return unknown
        if intent=='availability':return say('Available.','Available hai.')
        if intent=='price' and item.get('price') is not None:return item['name']+' · '+str(st.get('currency','PKR'))+' '+str(item['price'])
        return unknown
    return reply