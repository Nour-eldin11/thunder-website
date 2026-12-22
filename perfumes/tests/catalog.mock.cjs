const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const read=(name)=>fs.readFileSync(require('node:path').join(__dirname,'..',name),'utf8');
class El{
 constructor(tag='div'){this.tag=tag;this.children=[];this.events={};this.dataset={};this.attrs={};this._text='';this._value='';this.className='';this.hidden=false;this.open=false;this.classList={toggle:(name,yes)=>{const classes=new Set(this.className.split(' ').filter(Boolean));yes?classes.add(name):classes.delete(name);this.className=[...classes].join(' ');}};}
 set textContent(v){this._text=String(v);this.children=[];}get textContent(){return this._text+this.children.map(x=>x.textContent).join('');}
 set value(v){this._value=v;}get value(){return this._value||((this.tag==='select'&&this.children[0])?this.children[0].value:'');}
 append(...nodes){this.children.push(...nodes);} replaceChildren(...nodes){this._text='';this.children=nodes;} setAttribute(a,b){this.attrs[a]=b;}
 addEventListener(n,cb){(this.events[n]??=[]).push(cb);} fire(n,event={target:this}){for(const cb of this.events[n]||[])cb(event);}
 querySelectorAll(sel){return this.children.filter(x=>sel==='[data-filter]'&&x.dataset.filter);}
 closest(){return this;} showModal(){this.open=true;} close(){this.open=false;}
}
const ids=['product-grid','catalog-status','category-filters','product-search','load-more','catalog-retry','product-detail','detail-title','detail-body','detail-close'];
const elems=Object.fromEntries(ids.map(x=>[x,new El()]));elems['product-search'].tag='input';const cats=[{id:'a',name:'الزيوت',slug:'oil'},{id:'b',name:'العسل',slug:'honey'}];
const products=Array.from({length:14},(_,i)=>({id:'p'+i,name:i===0?'زيت الزيتون':'منتج '+i,description:i===0?'<img src=x onerror=alert(1)>':'وصف',image_url:null,category_id:i<13?'a':'b',product_variants:[{id:'v'+i,label:'250g',price:100,stock_quantity:5,is_active:true},{id:'w'+i,label:'500g',price:200,stock_quantity:0,is_active:true}]}));
let fail=false, requests=[];
const sandbox={URL,Intl,AbortController,setTimeout,clearTimeout,window:{EliteStoreConfig:{url:'https://example.invalid',publishableKey:'sb_publishable_mock',checkoutFunction:'thunder-checkout'}},document:{querySelector:s=>elems[s.slice(1)],querySelectorAll:()=>[],createElement:t=>new El(t)},fetch:async(url,opt)=>{requests.push({url:String(url),opt});if(fail)return {ok:false,status:503};const p=new URL(url);let rows=p.pathname.endsWith('categories')?cats:products;if(p.pathname.endsWith('products')){const c=p.searchParams.get('category_id'),q=p.searchParams.get('name');if(c)rows=rows.filter(x=>x.category_id===c.slice(3));if(q)rows=rows.filter(x=>x.name.includes(q.slice(7,-1)));const off=Number(p.searchParams.get('offset'));rows=rows.slice(off,off+Number(p.searchParams.get('limit')));}return{ok:true,json:async()=>rows}}};
vm.createContext(sandbox);vm.runInContext(read('js/supabase-client.js'),sandbox);vm.runInContext(read('js/catalog.js'),sandbox);
const wait=ms=>new Promise(r=>setTimeout(r,ms));const grid=elems['product-grid'];const flat=e=>[e,...e.children.flatMap(flat)];const find=(e,c)=>flat(e).find(x=>x.className===c);
(async()=>{await wait(20);assert.equal(grid.children.length,12);assert.equal(elems['category-filters'].children.length,3);assert.ok(requests[0].opt.headers.apikey.startsWith('sb_publishable_'));assert.equal(requests[0].opt.headers.Authorization,undefined);
 elems['load-more'].fire('click');await wait(20);assert.equal(grid.children.length,14);
 const first=grid.children[0];assert.ok(first.textContent.includes('<img src=x onerror=alert(1)>'));assert.equal(flat(first).filter(x=>x.tag==='img').length,0);
 find(first,'catalog-detail-button').fire('click');assert.equal(elems['product-detail'].open,true);const detail=elems['detail-body'];const sel=find(detail,'detail-variant');sel.value='w0';sel.fire('change');assert.match(find(detail,'catalog-price').textContent,/٢٠٠|200/);assert.match(find(detail,'detail-availability').textContent,/نفد المخزون/);elems['detail-close'].fire('click');assert.equal(elems['product-detail'].open,false);
 const fl=elems['category-filters'];fl.fire('click',{target:fl.children[2]});await wait(20);assert.equal(grid.children.length,1);assert.match(grid.textContent,/منتج 13/);
 fl.fire('click',{target:fl.children[0]});elems['product-search'].value='زيت';elems['product-search'].fire('input');await wait(300);assert.equal(grid.children.length,1);assert.match(grid.textContent,/زيت الزيتون/);
 fail=true;elems['product-search'].value='مشكلة';elems['product-search'].fire('input');await wait(300);assert.equal(elems['catalog-retry'].hidden,false);assert.match(elems['catalog-status'].textContent,/تعذر/);
 fail=false;elems['product-search'].value='';elems['catalog-retry'].fire('click');await wait(20);assert.equal(grid.children.length,12);console.log('PASS: mock DOM/API tests — paging, category, search, detail, availability, text safety, retry, publishable key header');
})().catch(e=>{console.error(e);process.exit(1)});
