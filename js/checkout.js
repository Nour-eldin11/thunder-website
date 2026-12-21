/* Guest COD checkout. No price or shipping value supplied by the browser is trusted. */
(() => {
 'use strict';
 const api=window.ThunderCatalogApi,cart=window.ThunderCart,$=id=>document.getElementById(id),dlg=$('checkout-dialog');if(!api||!cart||!dlg)return;
 const fmt=new Intl.NumberFormat('ar-EG',{style:'currency',currency:'EGP'}),money=n=>fmt.format(n/100),KEY='thunder-checkout-pending-v1';
 let quote=null,zones=[],available=false,busy=false,attempt=null,pending=null,finished=false;
 try{const x=JSON.parse(sessionStorage.getItem(KEY)||'null');if(x&&window.ThunderCartCore.idOK(x.key)&&/^[a-f0-9]{64}$/.test(x.hash))pending=x;}catch{}
 function savePending(value){pending=value;try{if(value)sessionStorage.setItem(KEY,JSON.stringify(value));else sessionStorage.removeItem(KEY);}catch{}}
 const msg=s=>{$('checkout-status').textContent=s;};
 const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
 const fields=['checkout-name','checkout-phone','checkout-zone','checkout-address'];
 function feeCents(v){const s=String(v);if(!/^\d{1,10}(\.\d{1,2})?$/.test(s))return null;const [w,f='']=s.split('.');return Number(w)*100+Number(f.padEnd(2,'0'));}
 function zone(){return zones.find(z=>z.id===$('checkout-zone').value);}
 function update(){const z=zone(),sum=quote?.subtotal;$('checkout-subtotal').textContent=sum==null?'—':money(sum);$('checkout-shipping').textContent=z?money(z.cents):'—';$('checkout-total').textContent=z&&sum!=null?money(sum+z.cents):'—';
  for(const f of fields)$(f).disabled=busy||!!attempt;$('checkout-submit').disabled=busy||(!attempt&&(!quote||!z||(!available&&!pending)));$('checkout-reload').disabled=busy||!!attempt;$('checkout-close').disabled=busy;$('checkout-submit').textContent=attempt?'إعادة محاولة نفس الطلب':'تأكيد الطلب';}
 async function call(name,data){const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),15000);try{return await api.rpc(name,data,controller.signal);}finally{clearTimeout(timer);}}
 async function refresh(){if(busy||attempt)return;busy=true;update();msg('جاري التحقق من السلة ومناطق الشحن…');try{await cart.refresh();quote=cart.quote();const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),12000);let r;try{r=await Promise.all([api.read('shipping_zones',{select:'id,governorate,area,fee,is_active',is_active:'eq.true',order:'governorate.asc,area.asc',limit:1000},controller.signal),call('checkout_available',{})]);}finally{clearTimeout(timer);}
  zones=r[0].filter(z=>z.is_active&&window.ThunderCartCore.idOK(z.id)&&feeCents(z.fee)!==null).map(z=>({...z,cents:feeCents(z.fee)}));available=r[1]===true;
  const previous=$('checkout-zone').value;$('checkout-zone').replaceChildren();const base=el('option','اختر منطقة الشحن');base.value='';$('checkout-zone').append(base);for(const z of zones){const opt=el('option',z.governorate+(z.area?' — '+z.area:'')+' · '+money(z.cents));opt.value=z.id;$('checkout-zone').append(opt);}if(zones.some(z=>z.id===previous))$('checkout-zone').value=previous;
  $('checkout-lines').replaceChildren();for(const x of quote?.items||[]){const line=el('div',undefined,'checkout-line');line.append(el('span',x.name+' · '+x.label+' × '+x.quantity),el('strong',money(x.unit_price_cents*x.quantity)));$('checkout-lines').append(line);}
  msg(pending?'هناك محاولة طلب لم نتأكد من نتيجتها. أعد إدخال نفس البيانات بالضبط لتجنب التكرار.':!quote?'راجع السلة: بعض المنتجات غير متاحة أو تغير المخزون.':!zones.length?'لا توجد مناطق شحن متاحة حاليًا.':!available?'استقبال الطلبات غير متاح حاليًا. يمكنك مراجعة البيانات دون إرسال طلب.':'راجع البيانات والإجمالي قبل التأكيد.');
 }catch{quote=null;zones=[];available=false;msg('تعذر تحميل بيانات الطلب. اضغط تحديث.');}finally{busy=false;update();}}
 function phone(v){v=v.replace(/[٠-٩۰-۹]/g,c=>String('٠١٢٣٤٥٦٧٨٩'.includes(c)?'٠١٢٣٤٥٦٧٨٩'.indexOf(c):'۰۱۲۳۴۵۶۷۸۹'.indexOf(c))).replace(/[ ()-]/g,'');if(/^\+20\d{10}$/.test(v))v='0'+v.slice(3);if(/^0020\d{10}$/.test(v))v='0'+v.slice(4);return v;}
 function request(){const z=zone(),p_name=$('checkout-name').value.trim(),p_phone=phone($('checkout-phone').value),p_address=$('checkout-address').value.trim();if(!quote||!z||p_name.length<2||p_name.length>150||p_address.length<5||p_address.length>500||!/^01[0125]\d{8}$/.test(p_phone)||/[\x00-\x1f\x7f]/.test(p_name+p_address))return null;return {p_name,p_phone,p_address,p_zone:z.id,p_shipping_cents:z.cents,p_items:quote.items.map(({variant_id,quantity,unit_price_cents})=>({variant_id,quantity,unit_price_cents})).sort((a,b)=>a.variant_id.localeCompare(b.variant_id))};}
 async function fingerprint(payload,key){const arr=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(key+JSON.stringify(payload)));return [...new Uint8Array(arr)].map(x=>x.toString(16).padStart(2,'0')).join('');}
 function close(){if(busy)return;dlg.close();if(!finished)cart.open();}
 async function open(){if(busy)return;cart.close();if(!dlg.open)dlg.showModal();if(finished){finished=false;$('checkout-success').hidden=true;$('checkout-form-wrap').hidden=false;$('checkout-form').reset();}if(!attempt)await refresh();else update();}
 const errors={P6001:'راجع الاسم ورقم الموبايل المصري والعنوان والكميات.',P6002:'لا يمكن إعادة استخدام رقم المحاولة مع بيانات مختلفة. تواصل مع المتجر للتأكد من الطلب السابق.',P6003:'استقبال الطلبات غير متاح حاليًا.',P6004:'تم الوصول إلى حد الطلبات المؤقت. حاول لاحقًا.',P6005:'تغير السعر أو المخزون أو الشحن. حدّث البيانات وراجع الإجمالي قبل التأكيد.'};
 $('checkout-form').addEventListener('submit',async e=>{e.preventDefault();if(busy||finished)return;busy=true;update();try{
  if(!attempt){if(!available&&!pending){msg(errors.P6003);return;}const payload=request();if(!payload){msg(errors.P6001);return;}
   const key=pending?.key||crypto.randomUUID(),hash=await fingerprint(payload,key);
   if(pending&&pending.hash!==hash){msg('بيانات الطلب تختلف عن المحاولة السابقة غير المؤكدة. أعد إدخال نفس البيانات أو تواصل مع المتجر قبل طلب جديد.');return;}
   attempt={p_key:key,...payload};savePending({key,hash});
  }
  update();msg('جاري تسجيل طلبك… لا تغلق الصفحة.');
  const r=await call('place_cod_order',attempt);if(!r||typeof r.order_number!=='string'||!Number.isFinite(Number(r.total)))throw Error('Unexpected checkout response');
  cart.consume(attempt.p_items);savePending(null);attempt=null;finished=true;$('checkout-form').reset();$('checkout-form-wrap').hidden=true;$('checkout-success').hidden=false;$('checkout-order-number').textContent=r.order_number;$('checkout-order-total').textContent='الإجمالي عند الاستلام: '+fmt.format(Number(r.total));
 }catch(e){if(errors[e.code]&&e.code!=='P6002'){attempt=null;savePending(null);if(e.code==='P6005'){quote=null;available=false;}msg(errors[e.code]);}
 else if(e.code==='P6002'){msg(errors.P6002);}
 else msg(attempt?'لم نتأكد من وصول الطلب. اضغط إعادة محاولة نفس الطلب؛ لن يتكرر إذا تم تسجيله.':'تعذر تجهيز الطلب. حاول مرة أخرى.');
 }finally{busy=false;update();}});
 $('checkout-zone').addEventListener('change',update);$('checkout-reload').addEventListener('click',refresh);$('checkout-close').addEventListener('click',close);$('checkout-done').addEventListener('click',()=>{dlg.close();document.getElementById('products').scrollIntoView({behavior:'smooth'});});dlg.addEventListener('cancel',e=>{e.preventDefault();close();});
 window.ThunderCheckout={open};
})();