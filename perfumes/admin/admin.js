(() => {
 'use strict';
 const $=id=>document.getElementById(id), sb=window.ThunderAdminAuth;
 const panels=['loading-panel','login-panel','mfa-panel'], statusNames={new:'جديد',confirmed:'مؤكد',processing:'قيد التجهيز',shipped:'تم الشحن',delivered:'تم التسليم',cancelled:'ملغي'};
 let sessionUser=null,role=null,factorId=null,verified=false,working=false,run=0,mfaFactors=[],verifyInProgress=false;
 const hidden=(id,value)=>{$(id).hidden=value;};
 const msg=(id,value='')=>{$(id).textContent=value;};
 const button=(id,disabled)=>{$(id).disabled=disabled;};
 const node=(tag,cls,text)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(text!==undefined)e.textContent=text;return e;};
 const format=n=>new Intl.NumberFormat('ar-EG').format(Number(n)||0);
 const currency=n=>new Intl.NumberFormat('ar-EG',{style:'currency',currency:'EGP'}).format(Number(n)||0);
 function authPanel(panel){hidden('dashboard',true);hidden('auth-shell',false);for(const p of panels)hidden(p,p!==panel);}
 function clearMfa(){factorId=null;mfaFactors=[];verifyInProgress=false;$('mfa-qr').removeAttribute('src');msg('mfa-secret');$('otp').value='';hidden('qr-panel',true);hidden('enroll-button',true);hidden('factor-wrap',true);hidden('mfa-form',true);msg('mfa-error');}
 function clearDashboard(){window.ThunderOrdersAdmin?.close();window.ThunderShippingAdmin?.close();window.ThunderCSVAdmin?.close();window.ThunderCatalogAdmin?.close();verified=false;sessionUser=null;role=null;for(const id of ['metric-orders','metric-products','metric-pending','metric-sales'])msg(id,'—');$('status-chart').replaceChildren();$('recent-orders').replaceChildren();for(const id of ['account-email','settings-email','settings-role','role-badge','dashboard-message'])msg(id);}
 function loginPanel(error=''){clearDashboard();clearMfa();$('password').value='';authPanel('login-panel');msg('login-error',error);}
 async function signOut(error=''){
  ++run;clearDashboard();clearMfa();try{await sb?.auth.signOut({scope:'local'});}catch{}finally{try{sessionStorage.removeItem('elite-house-admin-session-v1');}catch{}loginPanel(error);}
 }
 async function guard(){
  const current=++run;clearDashboard();clearMfa();authPanel('loading-panel');
  try{
   if(!sb){loginPanel('تعذر تحميل خدمة تسجيل الدخول. أعد تحميل الصفحة.');return;}
   const {data:sessionData,error:sessionError}=await sb.auth.getSession();if(current!==run)return;
   if(sessionError||!sessionData?.session){loginPanel();return;}
   const {data:userData,error:userError}=await sb.auth.getUser();if(current!==run)return;
   if(userError||!userData?.user){await signOut('انتهت الجلسة أو تعذر التحقق منها.');return;}
   const user=userData.user;
   const {data:profile,error:profileError}=await sb.from('admin_profiles').select('role').eq('user_id',user.id).maybeSingle();if(current!==run)return;
   if(profileError||!profile||!['owner','admin'].includes(profile.role)){await signOut('الحساب غير مخوّل بإدارة المتجر.');return;}
   sessionUser=user;role=profile.role;
   const {data:aal,error:aalError}=await sb.auth.mfa.getAuthenticatorAssuranceLevel();if(current!==run)return;
   if(aalError)throw aalError;
   if(aal?.currentLevel==='aal2'){await showDashboard(current);return;}
   const {data:factors,error:factorError}=await sb.auth.mfa.listFactors();if(current!==run)return;
   if(factorError)throw factorError;
   authPanel('mfa-panel');
   mfaFactors=(factors?.totp||[]).filter(f=>f.status==='verified');
   if(mfaFactors.length){
    const sel=$('factor');sel.replaceChildren();
    mfaFactors.forEach((f,i)=>{const e=node('option','',f.friendly_name||'جهاز مصادقة '+(i+1));e.value=f.id;sel.append(e);});
    factorId=mfaFactors[0].id;hidden('factor-wrap',mfaFactors.length===1);hidden('mfa-form',false);
    msg('mfa-title','التحقق بخطوتين');msg('mfa-description','أدخل رمز تطبيق المصادقة لهذا الحساب.');
   }else{
    msg('mfa-title','تفعيل التحقق بخطوتين');msg('mfa-description','لحماية بيانات المتجر، اربط تطبيق مصادقة قبل دخول لوحة التحكم.');hidden('enroll-button',false);
   }
  }catch(e){if(current===run)await signOut('تعذر التحقق من الجلسة. أعد تسجيل الدخول.');}
 }
 async function showDashboard(current){
  if(current!==run||!sessionUser||!role)return;verified=true;hidden('auth-shell',true);hidden('dashboard',false);
  const name=role==='owner'?'المالك':'مدير';msg('role-badge',name);msg('account-email',sessionUser.email||'');msg('settings-email',sessionUser.email||'');msg('settings-role',name);view('overview');
 }
 async function metrics(){
  if(!verified)return;const current=run;button('refresh',true);msg('dashboard-message');
  try{
   const [{data:m,error:me},{data:orders,error:oe}]=await Promise.all([sb.rpc('admin_dashboard_metrics'),sb.from('orders').select('order_number,status,total,created_at').order('created_at',{ascending:false}).limit(5)]);
   if(current!==run||!verified)return;if(me||oe||!m)throw Error('Metrics');
   msg('metric-orders',format(m.total_orders));msg('metric-products',format(m.total_products));msg('metric-pending',format(m.pending_orders));msg('metric-sales',currency(m.delivered_sales));
   const chart=$('status-chart');chart.replaceChildren();
   for(const [key,label] of Object.entries(statusNames)){const row=node('div','status-row');const p=node('progress');p.max=Math.max(1,Number(m.total_orders)||0);p.value=Number(m.status_counts?.[key])||0;p.setAttribute('aria-label',label);row.append(node('span','',label),p,node('span','',format(p.value)));chart.append(row);}
   const recent=$('recent-orders');recent.replaceChildren();if(!orders?.length)recent.append(node('p','empty','لا توجد طلبات حتى الآن.'));
   else{const wrap=node('div','table-wrap'),table=node('table','orders-table'),head=node('thead'),body=node('tbody'),tr=node('tr');['الطلب','الحالة','الإجمالي'].forEach(t=>tr.append(node('th','',t)));head.append(tr);for(const o of orders){const row=node('tr');row.append(node('td','',o.order_number),node('td','',statusNames[o.status]||'—'),node('td','',currency(o.total)));body.append(row);}table.append(head,body);wrap.append(table);recent.append(wrap);}
  }catch{if(current===run){for(const id of ['metric-orders','metric-products','metric-pending','metric-sales'])msg(id,'—');$('status-chart').replaceChildren();$('recent-orders').replaceChildren();msg('dashboard-message','تعذر تحميل الإحصائيات. تحقق من الاتصال ثم اضغط تحديث.');}}
  finally{if(current===run)button('refresh',false);}
 }
 const modules={shipping:['مناطق الشحن','إدارة مناطق التوصيل والرسوم.'],products:['المنتجات والتصنيفات','إضافة المنتجات والأحجام والتصنيفات وتعديلها ستكون متاحة في المرحلة الرابعة.'],inventory:['المخزون','إدارة الكميات وسجل المخزون ستكون متاحة في المرحلة الرابعة.'],orders:['الطلبات','إدارة الطلبات وتحديث حالتها ستكون متاحة بعد تنفيذ إتمام الشراء.'],import:['الاستيراد والتصدير','رفع ملفات CSV ومراجعتها وتصدير المنتجات ستكون متاحة في المرحلة 4B.']};
 function view(id){
  if(!verified)return;for(const e of document.querySelectorAll('[data-view]')){const active=e.dataset.view===id;e.classList.toggle('active',active);if(active)e.setAttribute('aria-current','page');else e.removeAttribute('aria-current');}
  hidden('overview',id!=='overview');hidden('settings',id!=='settings');const catalog=['products','inventory'].includes(id)&&!!window.ThunderCatalogAdmin;
  const csv=id==='import'&&!!window.ThunderCSVAdmin;
  const shipping=id==='shipping'&&!!window.ThunderShippingAdmin;
  const orders=id==='orders'&&!!window.ThunderOrdersAdmin;
  hidden('orders-view',!orders);hidden('shipping-view',!shipping);hidden('csv-view',!csv);hidden('catalog-view',!catalog);hidden('next-stage',orders||shipping||catalog||csv||!modules[id]);
  if(orders)window.ThunderOrdersAdmin.open();else window.ThunderOrdersAdmin?.close();
  if(shipping)window.ThunderShippingAdmin.open();else window.ThunderShippingAdmin?.close();
  if(csv)window.ThunderCSVAdmin.open();else window.ThunderCSVAdmin?.close();
  if(catalog)window.ThunderCatalogAdmin.open(id);else window.ThunderCatalogAdmin?.close();
  const title=id==='overview'?'نظرة عامة':id==='settings'?'الإعدادات والأمان':modules[id]?.[0];msg('view-title',title||'نظرة عامة');
  if(modules[id]){msg('module-title',modules[id][0]);msg('module-description',modules[id][1]);}if(id==='overview')metrics();
  $('sidebar').classList.remove('open');$('menu-toggle').setAttribute('aria-expanded','false');
 }
 $('login-form').addEventListener('submit',async e=>{
  e.preventDefault();if(working||!sb)return;working=true;button('login-submit',true);msg('login-error');
  try{const email=$('email').value.trim(),password=$('password').value;const {error}=await sb.auth.signInWithPassword({email,password});$('password').value='';if(error){msg('login-error','بيانات الدخول غير صحيحة أو تعذر الاتصال.');return;}await guard();}
  catch{$('password').value='';msg('login-error','تعذر تسجيل الدخول. حاول مجددًا.');}
  finally{working=false;button('login-submit',false);}
 });
 $('toggle-password').addEventListener('click',()=>{let show=$('password').type==='password';$('password').type=show?'text':'password';msg('toggle-password',show?'إخفاء':'إظهار');$('toggle-password').setAttribute('aria-pressed',String(show));});
 $('enroll-button').addEventListener('click',async()=>{
  if(!sessionUser||working)return;working=true;button('enroll-button',true);msg('mfa-error');
  try{
   // Discard only this user's own unverified TOTP enrollments after interruption.
   const {data:list,error:listError}=await sb.auth.mfa.listFactors();if(listError)throw listError;
   for(const f of (list?.all||[]).filter(f=>f.factor_type==='totp'&&f.status==='unverified')){const {error}=await sb.auth.mfa.unenroll({factorId:f.id});if(error)throw error;}
   const {data,error}=await sb.auth.mfa.enroll({factorType:'totp',friendlyName:'ELITE HOUSE Admin'});if(error||!data?.totp)throw error||Error('Enrollment');
   factorId=data.id;const raw=data.totp.qr_code;
   if(typeof raw!=='string'||(!raw.startsWith('data:image/svg+xml;')&&!raw.trim().startsWith('<svg')))throw Error('Unexpected QR format');
   $('mfa-qr').src=raw.startsWith('data:image/svg+xml;')?raw:'data:image/svg+xml;charset=utf-8,'+encodeURIComponent(raw);msg('mfa-secret',data.totp.secret);hidden('qr-panel',false);hidden('mfa-form',false);hidden('enroll-button',true);
  }catch{msg('mfa-error','تعذر إعداد المصادقة. جرّب مرة أخرى؛ إن استمرت المشكلة تواصل مع مسؤول المتجر.');}
  finally{working=false;button('enroll-button',false);}
 });
 $('factor').addEventListener('change',()=>{factorId=$('factor').value;});
 $('mfa-form').addEventListener('submit',async e=>{
  e.preventDefault();if(!factorId||working)return;const code=$('otp').value.trim();if(!/^\d{6}$/.test(code)){msg('mfa-error','أدخل 6 أرقام.');return;}working=true;verifyInProgress=true;button('mfa-submit',true);msg('mfa-error');
  try{const {data:ch,error:ce}=await sb.auth.mfa.challenge({factorId});if(ce)throw ce;const {error:ve}=await sb.auth.mfa.verify({factorId,challengeId:ch.id,code});$('otp').value='';if(ve)throw ve;await guard();}
  catch{$('otp').value='';msg('mfa-error','رمز التحقق غير صحيح أو منتهي. جرّب الرمز الحالي.');}
  finally{working=false;verifyInProgress=false;button('mfa-submit',false);}
 });
 for(const id of ['logout','mfa-logout','settings-logout'])$(id).addEventListener('click',()=>signOut());
 $('refresh').addEventListener('click',metrics);$('module-back').addEventListener('click',()=>view('overview'));for(const e of document.querySelectorAll('[data-view]'))e.addEventListener('click',()=>view(e.dataset.view));
 $('menu-toggle').addEventListener('click',()=>{const isOpen=$('sidebar').classList.toggle('open');$('menu-toggle').setAttribute('aria-expanded',String(isOpen));});
 if(sb)sb.auth.onAuthStateChange((event)=>{if(event==='SIGNED_OUT'){++run;loginPanel();}else if(event==='TOKEN_REFRESHED'&&verified&&!verifyInProgress){setTimeout(()=>guard(),0);}});
 window.addEventListener('pageshow',e=>{if(e.persisted)guard();});guard();
})();