const fs=require('node:fs'), vm=require('node:vm'), assert=require('node:assert/strict'), path=require('node:path');
const root=path.resolve(__dirname,'..');
const html=fs.readFileSync(path.join(root,'admin/index.html'),'utf8'), code=fs.readFileSync(path.join(root,'admin/admin.js'),'utf8');
class Element {
 constructor(){this.hidden=false;this.textContent='';this.value='';this.type='password';this.children=[];this.events={};const s=new Set();this.classList={toggle:(k,v)=>{if(v===undefined)v=!s.has(k);v?s.add(k):s.delete(k);return v;},remove:k=>s.delete(k)};}
 addEventListener(k,f){this.events[k]=f;} setAttribute(){} removeAttribute(k){delete this[k];} replaceChildren(){this.children=[];} append(...v){this.children.push(...v);}
 async fire(k){await this.events[k]({preventDefault(){}});}
}
function scenario({role='owner',aal='aal1',signed=true,existing=true}={}){
 const els=Object.fromEntries([...html.matchAll(/id="([^"]+)"/g)].map(m=>[m[1],new Element()]));
 const links=[...html.matchAll(/data-view="([^"]+)"/g)].map(m=>Object.assign(new Element(),{dataset:{view:m[1]}}));
 let calls=0, signouts=0, enrolled=false;
 const factors=()=>({totp:existing?[{id:'factor',status:'verified'}]:[],all:[]});
 const auth={getSession:async()=>({data:{session:signed?{}:null}}),getUser:async()=>({data:{user:{id:'test',email:'test@example.invalid'}}}),signOut:async()=>{signed=false;signouts++;},signInWithPassword:async()=>{signed=true;return {};},onAuthStateChange(){},mfa:{getAuthenticatorAssuranceLevel:async()=>({data:{currentLevel:aal}}),listFactors:async()=>({data:factors()}),enroll:async()=>{enrolled=true;return {data:{id:'new',totp:{qr_code:'<svg></svg>',secret:'FAKE'}}};},challenge:async()=>({data:{id:'challenge'}}),verify:async({code})=>{if(code!=='123456')return {error:{}};aal='aal2';return {};} }};
 const sb={auth,from:t=>t==='admin_profiles'?{select:()=>({eq:()=>({maybeSingle:async()=>({data:role?{role}:null})})})}:{select:()=>({order:()=>({limit:async()=>({data:[]})})})},rpc:async()=>{calls++;return {data:{total_orders:2,total_products:3,pending_orders:1,delivered_sales:200,status_counts:{new:1,delivered:1}}};}};
 const document={getElementById:id=>{assert.ok(els[id],id);return els[id];},createElement:()=>new Element(),querySelectorAll:()=>links};
 vm.runInNewContext(code,{window:{ThunderAdminAuth:sb,addEventListener(){}},document,sessionStorage:{removeItem(){}},setTimeout,Intl,console});
 return {els,links,calls:()=>calls,signouts:()=>signouts,enrolled:()=>enrolled};
}
const tick=()=>new Promise(r=>setTimeout(r,20));
(async()=>{
 let x=scenario({signed:false});await tick();assert.equal(x.els['login-panel'].hidden,false);assert.equal(x.calls(),0);
 x=scenario({role:null,aal:'aal2'});await tick();assert.equal(x.els.dashboard.hidden,true);assert.equal(x.signouts(),1);assert.equal(x.calls(),0);
 x=scenario();await tick();assert.equal(x.els['mfa-panel'].hidden,false);assert.equal(x.els.dashboard.hidden,true);assert.equal(x.calls(),0);
 x.els.otp.value='111111';await x.els['mfa-form'].fire('submit');assert.ok(x.els['mfa-error'].textContent);assert.equal(x.calls(),0);
 x.els.otp.value='123456';await x.els['mfa-form'].fire('submit');assert.equal(x.els.dashboard.hidden,false);assert.equal(x.calls(),1);assert.equal(x.els['status-chart'].children.length,6);
 await x.links.find(e=>e.dataset.view==='products').fire('click');assert.equal(x.els['next-stage'].hidden,false);
 await x.els.logout.fire('click');assert.equal(x.els.dashboard.hidden,true);assert.equal(x.els['login-panel'].hidden,false);assert.equal(x.els['metric-orders'].textContent,'—');
 x=scenario({existing:false});await tick();assert.equal(x.els['enroll-button'].hidden,false);await x.els['enroll-button'].fire('click');assert.equal(x.enrolled(),true);assert.equal(x.els['qr-panel'].hidden,false);x.els.otp.value='123456';await x.els['mfa-form'].fire('submit');assert.equal(x.els.dashboard.hidden,false);assert.equal(x.els['mfa-qr'].src,undefined);
 console.log('PASS: anonymous, non-admin, MFA challenge and enrollment, wrong code, metrics, navigation, logout (mock SDK)');
})().catch(e=>{console.error(e);process.exitCode=1;});
