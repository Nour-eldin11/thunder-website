/* Stage 2 – Dynamic catalog. DOM text APIs prevent product text becoming HTML. */
(() => {
 'use strict';
 const api=window.ThunderCatalogApi, qs=s=>document.querySelector(s);
 const grid=qs('#product-grid'), status=qs('#catalog-status'), filters=qs('#category-filters'), search=qs('#product-search'), more=qs('#load-more'), retry=qs('#catalog-retry'), dialog=qs('#product-detail');
 if(!grid||!api)return;
 const PAGE=12, priceFmt=new Intl.NumberFormat('ar-EG',{style:'currency',currency:'EGP'});
 let categories=[], active='all', page=0, request=null, timer=null, pending=false, loaded=0, categoriesReady=false;
 const make=(tag,cls,value)=>{const el=document.createElement(tag);if(cls)el.className=cls;if(value!==undefined)el.textContent=value;return el;};
 const price=n=>priceFmt.format(Number(n));
 const variants=p=>(Array.isArray(p.product_variants)?p.product_variants:[]).filter(v=>v.is_active&&Number.isFinite(Number(v.price))&&Number(v.price)>0);
 function image(url,alt){
  const frame=make('div','product-image catalog-photo');
  const fallback=()=>frame.replaceChildren(make('span','catalog-image-placeholder','لا توجد صورة'));
  try{const parsed=new URL(url);if(parsed.protocol!=='https:')throw Error('image');const img=make('img');img.src=parsed.href;img.alt=alt;img.loading='lazy';img.addEventListener('error',fallback,{once:true});frame.append(img);}catch{fallback();}
  return frame;
 }
 function whatsapp(product,variant){
  const link=make('a','catalog-inquiry','استفسر عن المنتج');
  const url=new URL('https://wa.me/201044222887');url.searchParams.set('text','ممكن تفاصيل '+product.name+(variant?' - '+variant.label:'')+'؟');link.href=url.href;link.target='_blank';link.rel='noopener noreferrer';return link;
 }
 function details(product){
  qs('#detail-title').textContent=product.name;
  const body=qs('#detail-body');body.replaceChildren();
  const gallery=make('div','detail-gallery');const photos=[product.image_url,...(product.product_images||[]).sort((a,b)=>a.sort_order-b.sort_order).map(x=>x.image_url)].filter(Boolean);
  for(const url of [...new Set(photos)].slice(0,8))gallery.append(image(url,product.name));
  if(!gallery.children.length)gallery.append(image(null,product.name));
  body.append(gallery,make('p','detail-description',product.description||'لا يوجد وصف إضافي.'));
  const sizeLabel=make('label','detail-label','الحجم');sizeLabel.htmlFor='detail-variant';
  const select=make('select','detail-variant');select.id='detail-variant';select.className='detail-variant';
  const vs=variants(product);
  for(const v of vs){const option=make('option','',v.label+(v.stock_quantity===0?' — نفد المخزون':''));option.value=v.id;select.append(option);}
  const pricing=make('p','catalog-price'), availability=make('p','detail-availability'), linkWrap=make('div','detail-inquiry');
  const cart=window.ThunderCart,order=make('div','detail-cart'),qtyLabel=make('label','detail-label','الكمية'),quantity=make('input','detail-quantity'),add=make('button','cart-primary','أضف إلى السلة'),message=make('p','detail-cart-message');quantity.id='detail-quantity';qtyLabel.htmlFor=quantity.id;quantity.type='number';quantity.min='1';quantity.step='1';quantity.value='1';quantity.inputMode='numeric';add.type='button';message.setAttribute('role','status');let adding=false;
  function update(){const v=vs.find(x=>x.id===select.value);pricing.textContent=v?price(v.price):'غير متاح';availability.textContent=v&&Number(v.stock_quantity)>0?'متوفر':'نفد المخزون';linkWrap.replaceChildren(whatsapp(product,v));quantity.max=String(Math.max(1,Math.min(99,Number(v?.stock_quantity)||0)));quantity.disabled=adding||!v||Number(v.stock_quantity)<=0;add.disabled=adding||!v||Number(v.stock_quantity)<=0;}
  select.addEventListener('change',()=>{quantity.value='1';message.textContent='';update();});
  add.addEventListener('click',async()=>{if(adding||!cart)return;const v=vs.find(x=>x.id===select.value),n=Number(quantity.value);if(!v||!Number.isInteger(n)||n<1||n>Math.min(99,Number(v.stock_quantity))){message.textContent='اختر كمية متاحة وصحيحة.';return;}adding=true;select.disabled=true;update();message.textContent='جاري التحقق من التوافر…';try{const r=await cart.add(v.id,n);message.textContent=r.message;if(r.ok){dialog.close();cart.open();}}catch{message.textContent='تعذر إضافة المنتج. حاول مرة أخرى.';}finally{adding=false;select.disabled=false;update();}});
  body.append(sizeLabel,select,pricing,availability);if(cart){order.append(qtyLabel,quantity,add,message);body.append(order);}body.append(linkWrap);update();
  if(!dialog.open)dialog.showModal();
 }
 qs('#detail-close').addEventListener('click',()=>dialog.close());
 dialog.addEventListener('click',e=>{if(e.target===dialog)dialog.close();});
 function card(p){
  const vs=variants(p);if(!vs.length)return null;
  const node=make('article','product border-t border-stone-400 pt-3');
  const ava=vs.filter(v=>Number(v.stock_quantity)>0), choices=ava.length?ava:vs;
  const low=Math.min(...choices.map(v=>Number(v.price))), high=Math.max(...choices.map(v=>Number(v.price)));
  const button=make('button','catalog-detail-button','عرض التفاصيل');button.type='button';button.addEventListener('click',()=>details(p));
  const desc=make('p','catalog-description',p.description||'');const stock=make('span','catalog-stock'+(ava.length?'':' sold-out'),ava.length?'متوفر':'نفد المخزون');
  node.append(image(p.image_url,p.name),make('h3','product-title text-lg font-semibold mt-4',p.name),desc,make('div','catalog-price',(low!==high?'من ':'')+price(low)),stock,button);
  return node;
 }
 async function loadCategories(signal){
  const result=await api.read('categories',{select:'id,name,slug,sort_order',is_active:'eq.true',order:'sort_order.asc,id.asc',limit:100},signal);
  categories=result;categoriesReady=true;filters.replaceChildren();
  for(const category of [{slug:'all',name:'الكل'},...categories]){
   const btn=make('button','filter',category.name);btn.type='button';btn.dataset.filter=category.slug;btn.setAttribute('aria-pressed',String(active===category.slug));btn.classList.toggle('active',active===category.slug);filters.append(btn);
  }
 }
 function selectCategory(slug){
  active=slug;
  for(const b of filters.querySelectorAll('[data-filter]')){const yes=b.dataset.filter===slug;b.classList.toggle('active',yes);b.setAttribute('aria-pressed',String(yes));}
  clearTimeout(timer);load(true);
 }
 filters.addEventListener('click',e=>{const btn=e.target.closest('[data-filter]');if(btn)selectCategory(btn.dataset.filter);});
 document.querySelectorAll('[data-go]').forEach(a=>a.addEventListener('click',()=>selectCategory(a.dataset.go)));
 async function load(reset){
  if(reset){request?.abort();page=0;loaded=0;grid.replaceChildren();}
  else if(pending)return;
  const controller=new AbortController();request=controller;pending=true;grid.setAttribute('aria-busy','true');more.hidden=true;retry.hidden=true;status.textContent='جاري تحميل المنتجات…';
  const timeout=setTimeout(()=>controller.abort('timeout'),12000);
  try{
   if(!categoriesReady)await loadCategories(controller.signal);
   if(request!==controller)return;
   const cat=categories.find(c=>c.slug===active);
   if(active!=='all'&&!cat){status.textContent='لا توجد منتجات في هذا القسم الآن.';return;}
   const params={select:'id,name,description,image_url,category_id,product_variants!inner(id,sku,label,price,stock_quantity,is_active),product_images(image_url,alt_text,sort_order)',is_active:'eq.true','product_variants.is_active':'eq.true',order:'name.asc,id.asc',limit:PAGE+1,offset:page*PAGE};
   if(cat)params.category_id='eq.'+cat.id;
   const query=search.value.trim().replace(/[%*_\\]/g,' ').trim();
   if(query)params.name='ilike.*'+query+'*';
   const result=await api.read('products',params,controller.signal);
   if(request!==controller)return;
   for(const p of result.slice(0,PAGE)){const el=card(p);if(el){grid.append(el);loaded++;}}
   page++;more.hidden=result.length<=PAGE;
   status.textContent=loaded?(loaded+' منتج'):'لا توجد منتجات متاحة الآن'+(search.value.trim()?' لهذا البحث.':'.');
  }catch(e){
   if(request!==controller)return;
   if(controller.signal.aborted&&controller.signal.reason!=='timeout')return;
   status.textContent='تعذر تحميل المنتجات. يرجى إعادة المحاولة.';retry.hidden=false;
  }finally{clearTimeout(timeout);if(request===controller){pending=false;grid.setAttribute('aria-busy','false');}}
 }
 search.addEventListener('input',()=>{clearTimeout(timer);request?.abort();timer=setTimeout(()=>load(true),250);});
 more.addEventListener('click',()=>load(false));retry.addEventListener('click',()=>load(true));
 load(true);
})();
