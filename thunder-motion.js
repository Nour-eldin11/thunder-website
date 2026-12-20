/* Thunder: scroll-directed camera movement around an extruded, textured logo. */
(()=>{
 'use strict';
 const hero=document.querySelector('#home'),dock=document.querySelector('#thunder-dock'),actor=document.querySelector('#thunder-actor'),motion=actor?.querySelector('.thunder-logo-motion');
 if(!hero||!dock||!actor||!motion)return;
 const reduced=matchMedia('(prefers-reduced-motion: reduce)');
 let target=null,current=null,raf=0,lastTime=0,scene=null,spriteReady=false;const sprite=actor.querySelector('.thunder-blender-frames');
 const clamp=x=>Math.max(0,Math.min(1,x));
 const smooth=x=>x*x*(3-2*x);
 function measure(){
   const d=dock.getBoundingClientRect(),h=hero.getBoundingClientRect(),mobile=innerWidth<=560;
   const begin=scrollY+h.top,end=scrollY+d.top-innerHeight*.43;
   const p=clamp((scrollY-begin)/Math.max(1,end-begin)),e=smooth(p);
   const sw=mobile?250:470,sh=mobile?156:294,sx=innerWidth*(mobile?.05:.07),sy=innerHeight*(mobile?.17:.28);
   target={x:sx+(d.left-sx)*e,y:sy+(d.top-sy)*e,w:sw+(d.width-sw)*e,h:sh+(d.height-sh)*e,p,visible:d.bottom>=0&&h.top<=innerHeight};
   if(!current)current={...target};
   if(!raf)raf=requestAnimationFrame(tick);
 }
 function tick(time){
   raf=0;if(!target)return;
   const dt=Math.min(.06,Math.max(.001,(time-(lastTime||time-16))/1000));lastTime=time;
   const k=reduced.matches?1:1-Math.exp(-dt*11);
   for(const name of ['x','y','w','h','p'])current[name]+=(target[name]-current[name])*k;
   if(target.p>.999){current.x=target.x;current.y=target.y;current.w=target.w;current.h=target.h;}
   actor.style.width=current.w+'px';actor.style.height=current.h+'px';
   actor.style.transform=`translate3d(${current.x}px,${current.y}px,0)`;
   actor.style.visibility=target.visible?'visible':'hidden';
   actor.style.setProperty('--travel',current.p);actor.style.setProperty('--turn',(-16+Math.sin(current.p*Math.PI)*42*(1-current.p))+'deg');actor.style.setProperty('--tilt',(6*Math.sin(current.p*Math.PI))+'deg');
   actor.style.setProperty('--layer-depth',(.85-.55*smooth(current.p))+'px');
   if(spriteReady&&sprite){const frame=reduced.matches?0:Math.round(clamp(current.p)*71);sprite.style.backgroundPosition=(frame%8)*(100/7)+'% '+Math.floor(frame/8)*12.5+'%';}if(scene&&target.visible&&!spriteReady)scene.render(current.p,current.w,current.h,reduced.matches);
   const moving=['x','y','w','h','p'].some(n=>Math.abs(target[n]-current[n])>(n==='p'?.0005:.012));
   if(moving)raf=requestAnimationFrame(tick);else lastTime=0;
 }
 addEventListener('scroll',measure,{passive:true});addEventListener('resize',measure,{passive:true});
 reduced.addEventListener?.('change',measure);measure();
 if(sprite){const strip=new Image();strip.onload=()=>{spriteReady=true;actor.classList.add('blender-ready');measure()};strip.onerror=()=>{spriteReady=false;actor.classList.remove('blender-ready');measure()};strip.src='images/thunder-360-sprite.webp';}

 // If WebGL isn't available, the original layered cutout remains visible.
 const canvas=document.createElement('canvas');canvas.className='thunder-webgl';canvas.setAttribute('aria-hidden','true');motion.appendChild(canvas);
 const gl=canvas.getContext('webgl',{alpha:true,antialias:true,premultipliedAlpha:true});
 if(!gl)return;
 const vs=`attribute vec3 aPosition;attribute vec3 aNormal;attribute vec2 aUv;attribute float aSide;
 uniform vec2 uResolution;uniform vec2 uRotation;varying vec3 vNormal;varying vec2 vUv;varying float vSide;
 void main(){float cx=cos(uRotation.x),sx=sin(uRotation.x),cy=cos(uRotation.y),sy=sin(uRotation.y);
 mat3 rx=mat3(1.,0.,0.,0.,cx,sx,0.,-sx,cx);mat3 ry=mat3(cy,0.,-sy,0.,1.,0.,sy,0.,cy);
 mat3 rot=ry*rx;vec3 p=rot*aPosition;vNormal=normalize(rot*aNormal);vUv=aUv;vSide=aSide;
 float distance=4.8+p.z;float aspect=uResolution.x/uResolution.y;float lens=3.15;
 gl_Position=vec4(p.x*lens/aspect,p.y*lens,distance*.5,distance);}`;
 const fs=`precision mediump float;uniform sampler2D uLogo;varying vec3 vNormal;varying vec2 vUv;varying float vSide;
 void main(){vec3 n=normalize(vNormal);vec3 light=normalize(vec3(-.5,.75,-1.));float diffuse=max(dot(n,light),0.);
 vec4 tex=texture2D(uLogo,vUv);if(vSide<.5&&tex.a<.035)discard;
 float rim=pow(1.-abs(n.z),2.);float shine=pow(max(dot(reflect(-light,n),vec3(0.,0.,-1.)),0.),18.);
 vec3 edge=vec3(.16,.23,.26)*(0.42+diffuse*.85)+vec3(.15,.50,.72)*rim*.45+vec3(.65,.46,.17)*shine*.45;
 vec3 face=tex.rgb*(.76+diffuse*.24)+vec3(.13,.19,.22)*shine*.16;
 gl_FragColor=vSide>.5?vec4(edge,1.):vec4(face,tex.a);}`;
 function compile(type,source){let sh=gl.createShader(type);gl.shaderSource(sh,source);gl.compileShader(sh);if(!gl.getShaderParameter(sh,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(sh));return sh}
 let program;try{program=gl.createProgram();gl.attachShader(program,compile(gl.VERTEX_SHADER,vs));gl.attachShader(program,compile(gl.FRAGMENT_SHADER,fs));gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));}catch(error){console.warn('3D fallback',error);return}
 let image=new Image();image.onload=()=>{
  if(spriteReady)return;
  try{
   const sample=document.createElement('canvas');sample.width=160;sample.height=100;const c=sample.getContext('2d',{willReadFrequently:true});c.drawImage(image,0,0,160,100);const alpha=c.getImageData(0,0,160,100).data;
   const solid=(x,y)=>x>=0&&x<160&&y>=0&&y<100&&alpha[(y*160+x)*4+3]>120;
   const vertices=[];const W=1.6,H=1,depth=.16;
   const put=(x,y,z,nx,ny,nz,u,v,side)=>vertices.push(x,y,z,nx,ny,nz,u,v,side);
   const face=(z,nz)=>{const pts=[[-W,-H,0,0],[W,-H,1,0],[W,H,1,1],[-W,-H,0,0],[W,H,1,1],[-W,H,0,1]];pts.forEach(([x,y,u,v])=>put(x,y,z,0,0,nz,u,v,0))};
   function side(x1,y1,x2,y2,nx,ny){let p=[[x1,y1,depth],[x2,y2,depth],[x2,y2,-depth],[x1,y1,depth],[x2,y2,-depth],[x1,y1,-depth]];for(const [x,y,z] of p)put(x,y,z,nx,ny,0,.5,.5,1)}
   for(let y=0;y<100;y++)for(let x=0;x<160;x++)if(solid(x,y)){
     const l=-W+x*2*W/160,r=-W+(x+1)*2*W/160,t=H-y*2*H/100,b=H-(y+1)*2*H/100;
     if(!solid(x-1,y))side(l,t,l,b,-1,0);if(!solid(x+1,y))side(r,b,r,t,1,0);
     if(!solid(x,y-1))side(r,t,l,t,0,1);if(!solid(x,y+1))side(l,b,r,b,0,-1);
   }
   face(-depth,-1);face(depth,1);
   gl.useProgram(program);const buf=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,buf);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(vertices),gl.STATIC_DRAW);
   for(const [name,size,offset] of [['aPosition',3,0],['aNormal',3,12],['aUv',2,24],['aSide',1,32]]){const loc=gl.getAttribLocation(program,name);gl.enableVertexAttribArray(loc);gl.vertexAttribPointer(loc,size,gl.FLOAT,false,36,offset)}
   const tex=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,tex);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
   gl.enable(gl.DEPTH_TEST);gl.enable(gl.BLEND);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);gl.clearColor(0,0,0,0);
   const uResolution=gl.getUniformLocation(program,'uResolution'),uRotation=gl.getUniformLocation(program,'uRotation');
   scene={render(progress,width,height,staticMotion){const dpr=Math.min(devicePixelRatio||1,1.5);const w=Math.max(32,Math.ceil(width*dpr/16)*16),h=Math.max(32,Math.ceil(height*dpr/16)*16);if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h}gl.viewport(0,0,w,h);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);gl.useProgram(program);gl.uniform2f(uResolution,w,h);const arc=Math.sin(progress*Math.PI);gl.uniform2f(uRotation,staticMotion?0:.10*arc,staticMotion?0:-.42*arc);gl.drawArrays(gl.TRIANGLES,0,vertices.length/9)}};
   actor.classList.add('webgl-ready');canvas.addEventListener('webglcontextlost',()=>{actor.classList.remove('webgl-ready');scene=null});if(current)scene.render(current.p,current.w,current.h,reduced.matches);
  }catch(error){console.warn('3D fallback',error);scene=null;actor.classList.remove('webgl-ready')}
 };
 image.onerror=()=>{actor.classList.remove('webgl-ready')};image.src='images/thunder-cutout.png';
})();
