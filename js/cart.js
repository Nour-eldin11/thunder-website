/* Stage 5 cart controller. Reads only public catalog rows (RLS enforced). */
(() => {
 'use strict';
 const core=window.ThunderCartCore,api=window.ThunderCatalogApi,$=id=>document.getElementById(id);
 if(!core||!api||!$('cart-dialog'))return;
 let storage=null;try{storage=window.localStorage;}catch{}
 const cart=core.create(storage),dialog=$('cart-dialog'),fmt=new Intl.NumberFormat('ar-EG',{style:'currency',currency:'EGP'});
 let details=new Map(),fresh=false,busy=false,pendingStorage=false;
 const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
 const money=cents=>fmt.format(cents/100);
 const message=(s='')=>{$('cart-message').textContent=s;};
 const button=(title,fn,cls='cart-secondary')=>{const b=el('button',title,cls);b.type='button';b.addEventListener('click',fn);return b;};
 function count(){$('cart-count').textContent=String(cart.list().reduce((n,v)=>n+v.quantity,0));$('cart-open').setAttribute('aria-label','سلة التسوق، '+$('cart-count').textContent+' قطعة');}
 function image(url,name){const box=el('div',undefined,'cart-photo');try{const u=new URL(url);if(u.protocol!=='https:')throw Error();const img=el('img');img.src=u.href;img.alt=name;img.loading='lazy';img.addEventListener('error',()=>box.replaceChildren(el('span','—')));box.append(img);}catch{box.append(el('span','—'));}return box;}
 function render(){
  count();const lines=cart.list(),summary=core.summarize(lines,details),items=$('cart-items');items.replaceChildren();$('cart-refresh').disabled=busy||!lines.length;$('cart-refresh').hidden=!lines.length;$('cart-checkout').disabled=busy||!fresh||!summary.valid||!lines.length||!window.ThunderCheckout;
  if(!lines.length){items.append(el('p','سلة التسوق فارغة. اختر منتجًا وحجمًا من المتجر.','cart-empty'));$('cart-total').textContent=money(0);return;}
  for(const r of summary.rows){
   const d=r.detail,entry=el('article',undefined,'cart-line');entry.append(image(d?.image,d?.name||''));
   const info=el('div',undefined,'cart-line-info');info.append(el('h3',d?.name||'منتج غير متاح حاليًا'),el('p',d?.label||'','cart-size'));
   if(d)info.append(el('p',money(d.price)+' / القطعة','cart-unit'));
   if(!fresh)info.append(el('p','يلزم تحديث التوافر والسعر.','cart-warning'));else if(r.issue==='missing')info.append(el('p','المنتج أو الحجم لم يعد متاحًا. احذفه للمتابعة.','cart-warning'));else if(r.issue==='stock')info.append(el('p',d.stock?'المتاح '+d.stock+' فقط. قلل الكمية.':'نفد المخزون. احذف الحجم من السلة.','cart-warning'));
   const controls=el('div',undefined,'cart-line-controls'),minus=button('−',()=>change(r.variant_id,-1),'cart-qty-button'),plus=button('+',()=>change(r.variant_id,1),'cart-qty-button'),qty=el('span',String(r.quantity),'cart-qty-val');
   minus.setAttribute('aria-label','تقليل كمية '+(d?.name||'المنتج'));plus.setAttribute('aria-label','زيادة كمية '+(d?.name||'المنتج'));minus.disabled=busy||r.quantity<=1;plus.disabled=busy||!fresh||!d||r.quantity>=Math.min(d.stock,core.MAX_QTY);
   const remove=button('حذف',()=>removeLine(r.variant_id),'cart-remove');remove.disabled=busy;
   const stepper=el('div',undefined,'cart-stepper');stepper.append(minus,qty,plus);controls.append(stepper,remove);info.append(controls);
   if(d&&fresh&&!r.issue)info.append(el('strong',money(d.price*r.quantity),'cart-line-total'));entry.append(info);items.append(entry);
  }
  $('cart-total').textContent=fresh&&summary.total!==null?money(summary.total):'—';
 }
 async function lookup(ids){
  const unique=[...new Set(ids)].filter(core.idOK);
  if(!unique.length)return new Map();
  const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),12000);
  try{const data=await api.read('product_variants',{select:'id,label,price,stock_quantity,is_active,products!inner(name,image_url,is_active)',id:'in.('+unique.join(',')+')',is_active:'eq.true','products.is_active':'eq.true',limit:unique.length},controller.signal);const out=new Map();for(const raw of data){const d=core.row(raw);if(d&&unique.includes(d.id))out.set(d.id,d);}return out;}finally{clearTimeout(timer);}
 }
 const stockMessage='الكمية المطلوبة أكبر من المخزون المتاح.';
 const failText={stock:stockMessage,limit:'الحد الأقصى 50 حجمًا مختلفًا في السلة.',invalid:'اختر كمية من 1 إلى 99.'};
 function storageHint(){return cart.persistent()?'':' تعذر الحفظ في المتصفح؛ قد تفقد السلة بعد الإغلاق.';}
 async function operate(fn){if(busy)return {ok:false,message:'انتظر انتهاء العملية الحالية.'};busy=true;render();try{return await fn();}catch{fresh=false;return {ok:false,message:'تعذر الاتصال بالمتجر. حاول مجددًا.'};}finally{busy=false;render();if(pendingStorage){pendingStorage=false;onStorage();}}}
 async function refresh(){
  const r=await operate(async()=>{cart.reload();const ids=cart.list().map(x=>x.variant_id);try{const next=await lookup(ids);const changed=[...next].some(([id,v])=>details.has(id)&&details.get(id).price!==v.price);details=next;fresh=true;const summary=core.summarize(cart.list(),details);return{ok:true,message:(changed?'تم تحديث الأسعار. ': '')+(!summary.valid?'توجد كميات أو منتجات غير متاحة. راجع السلة.':'')+storageHint()};}catch{fresh=false;throw Error();}});message(r.message||'');return r;
 }
 async function add(id,amount){
  if(!core.idOK(id)||!Number.isInteger(amount)||amount<1||amount>core.MAX_QTY)return {ok:false,message:failText.invalid};
  return operate(async()=>{const item=(await lookup([id])).get(id.toLowerCase());if(!item)return {ok:false,message:'هذا الحجم غير متاح الآن.'};cart.reload();const qty=cart.quantity(item.id)+amount;const status=cart.set(item.id,qty,item.stock);if(status!=='ok')return {ok:false,message:qty>core.MAX_QTY?failText.invalid:failText[status]};details.set(item.id,item);fresh=false;return {ok:true,message:'تمت الإضافة إلى السلة.'+storageHint()};});
 }
 async function change(id,delta){
  const result=await operate(async()=>{cart.reload();const previous=cart.quantity(id);if(!previous)return {ok:false,message:'تم تغيير السلة في نافذة أخرى.'};const next=previous+delta;if(next<1)return{ok:false,message:'الحد الأدنى قطعة واحدة.'};if(delta<0){cart.set(id,next);return{ok:true,message:storageHint()};}
   const item=(await lookup([id])).get(id);if(!item){details.delete(id);return{ok:false,message:'هذا الحجم غير متاح الآن.'};}details.set(id,item);cart.reload();const qty=cart.quantity(id);if(!qty)return{ok:false,message:'تم تغيير السلة في نافذة أخرى.'};const s=cart.set(id,qty+1,item.stock);return{ok:s==='ok',message:s==='ok'?storageHint():failText[s]||stockMessage};
  });message(result.message||'');
 }
 function removeLine(id){if(busy)return;cart.reload();cart.set(id,0);details.delete(id);render();message('تم حذف المنتج من السلة.'+storageHint());}
 function open(){if(!dialog.open)dialog.showModal();fresh=false;render();message('جاري تحديث السلة…');return refresh();}
 function close(){if(dialog.open)dialog.close();}
 function onStorage(e){if(e&&e.key!==core.KEY&&e.key!==null)return;if(busy){pendingStorage=true;return;}cart.reload();fresh=false;render();if(dialog.open)refresh();}
 $('cart-open').addEventListener('click',open);$('cart-close').addEventListener('click',close);$('cart-continue').addEventListener('click',()=>{close();document.getElementById('products').scrollIntoView({behavior:'smooth'});});$('cart-refresh').addEventListener('click',refresh);dialog.addEventListener('click',e=>{if(e.target===dialog)close();});window.addEventListener('storage',onStorage);window.addEventListener('pageshow',e=>{if(e.persisted)onStorage();});
 function quote(){const s=core.summarize(cart.list(),details);if(!fresh||!s.valid||!s.rows.length)return null;return {subtotal:s.total,items:s.rows.map(r=>({variant_id:r.variant_id,quantity:r.quantity,unit_price_cents:r.detail.price,name:r.detail.name,label:r.detail.label}))};}
 function consume(orderItems){cart.reload();for(const item of orderItems){const current=cart.quantity(item.variant_id);if(current)cart.set(item.variant_id,Math.max(0,current-item.quantity));}fresh=false;render();}
 $('cart-checkout').addEventListener('click',()=>{if(busy||!window.ThunderCheckout)return;window.ThunderCheckout.open();});
 count();window.ThunderCart=Object.freeze({add,open,close,refresh,quote,consume,items:()=>cart.list()});
})();