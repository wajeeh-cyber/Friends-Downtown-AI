const {Cam,fit,proj,unproj,facing,rings,prism,solid,put,mk,seg,clamp,tween,tset,tval,tdone,register,pointer,disposer}=HL;

function mount({stage,svg,read}, lift) {
  const bag=disposer();
  const camera=Cam(36,.52,1.86);
  fit(camera,[[-53,-39,-6],[62,-39,0],[-53,42,0],[62,42,110],[46,32,113]],200,158);
  const project=proj(camera), front=facing(camera);
  const group=mk('g',{},svg);
  const floorNames=['Ground floor','First floor','Rooftop'];
  const floors=[
    [-46,-32,48,33,4,19],
    [-43,-29,43,28,34,48],
    [-37,-25,34,22,65,75],
  ];
  function createSolid(parent,x0,y0,x1,y1,r,z0,z1) {
    const shape=solid(parent);
    put(shape,prism(project,front,...rings(x0,y0,x1,y1,r,1.25),z0,z1));
    return shape;
  }
  createSolid(group,-54,-39,60,40,7,-6,0);
  for(let i=0;i<3;i++){
    createSolid(group,34+i*6,33,58,39,1.4,i*.8,2.6+i*.8);
  }
  const parts=floors.map(([x0,y0,x1,y1,z0,z1],i)=>{
    const layer=mk('g',{},group);
    const slab=createSolid(layer,x0,y0,x1,y1,5,z0,z1);
    if(i===2){
      createSolid(layer,-29,-18,28,-14,1.7,z1,z1+8);
      createSolid(layer,-29,-14,-25,11,1.7,z1,z1+8);
      for(const [x,y] of [[-14,0],[9,1],[9,13]])createSolid(layer,x-5,y-4,x+5,y+4,2,z1,z1+3);
    }else{
      const windows=[];
      for(let x=x0+10;x<x1-8;x+=15){
        windows.push(seg(project(x,y1,z0+4),project(x+9,y1,z0+4)));
        windows.push(seg(project(x,y1,z1-4),project(x+9,y1,z1-4)));
      }
      mk('path',{class:'nf lo',d:windows.join('')},layer);
    }
    return {layer,slab,motion:tween(0),drawn:null};
  });
  const pick=([sx,sy])=>{
    for(let i=floors.length-1;i>=0;i--){
      const [x0,y0,x1,y1,z0,z1]=floors[i];
      const [x,y]=unproj(camera,sx,sy,(z0+z1)/2);
      if(x>=x0-2&&x<=x1+2&&y>=y0-2&&y<=y1+3)return i;
    }
    return -1;
  };
  let active=-1;
  const frame=register(stage,(_dt,now)=>{
    let moving=false;
    for(const part of parts){
      const y=tval(part.motion,now).toFixed(2);
      if(y!==part.drawn){part.layer.setAttribute('transform',`translate(0,${y})`);part.drawn=y;}
      if(!tdone(part.motion,now))moving=true;
    }
    return moving;
  });
  function activate(index){
    active=index;
    const now=performance.now();
    for(const [i,part] of parts.entries()){
      const n=index<0?0:i===index?-lift:i>index?-lift*.28:0;
      tset(part.motion,n,now,Math.abs(i-Math.max(index,0))*35);
      part.slab.sil.classList.toggle('hi',i===(index<0?0:index));
    }
    read.textContent=floorNames[index]??'rest';
    frame.wake();
  }
  activate(-1);
  bag.add(pointer(stage,{
    move:point=>{const i=pick(point);if(i!==active)activate(i);},
    down:point=>{
      const i=pick(point);
      if(i>=0){
        activate(i);
        globalThis.FriendsFloor?.select(i);
      }
    },
    leave:()=>activate(-1),
  }));
  bag.add(frame.unregister);
  bag.add(()=>svg.replaceChildren());
  return {set:value=>{lift=clamp(value,0,16);activate(active);},destroy:bag.dispose};
}
hairline({
  name:'dining-house',
  means:'Three floors pull apart as you explore. Click a floor to see its tables in the restaurant preview.',
  rules:[1,2,4,7,9,10],
  range:[0,9,16],
  tour:[[202,202],[193,160],[193,111],null],
  mount,
});
