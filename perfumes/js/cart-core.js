/* Cart model. Only variant IDs and quantities persist; prices and availability come from the public catalog. */
(function(root){
 'use strict';
 const KEY='elite-house-cart-v1',MAX_LINES=50,MAX_QTY=99;
 const idOK=id=>typeof id==='string'&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id);
 function normalize(input){if(!Array.isArray(input))return [];const m=new Map();for(const x of input){if(!x||!idOK(x.variant_id)||!Number.isInteger(x.quantity)||x.quantity<1||x.quantity>MAX_QTY)continue;const id=x.variant_id.toLowerCase();if(!m.has(id)&&m.size>=MAX_LINES)continue;m.set(id,Math.min(MAX_QTY,(m.get(id)||0)+x.quantity));}return [...m].map(([variant_id,quantity])=>({variant_id,quantity}));}
 function cents(value){const s=String(value);if(!/^\d{1,10}(\.\d{1,2})?$/.test(s))return null;const [whole,fraction='']=s.split('.');const n=Number(whole)*100+Number(fraction.padEnd(2,'0'));return n>0&&Number.isSafeInteger(n)?n:null;}
 function row(raw){if(!raw||!idOK(raw.id)||raw.is_active!==true||!raw.products||raw.products.is_active!==true)return null;const price=cents(raw.price),stock=raw.stock_quantity;if(price===null||!Number.isInteger(stock)||stock<0)return null;return {id:raw.id.toLowerCase(),price,stock,name:String(raw.products.name||''),label:String(raw.label||''),image:raw.products.image_url||null};}
 function create(storage){
  let lines=[],persistent=true;
  function reload(){if(!storage||!persistent)return lines;try{const saved=storage.getItem(KEY);lines=normalize(saved?JSON.parse(saved):[]);}catch{persistent=false;}return lines;}
  function save(next){lines=normalize(next);try{if(!storage||!persistent)throw Error();storage.setItem(KEY,JSON.stringify(lines));}catch{persistent=false;}return list();}
  function list(){return lines.map(x=>({...x}));}
  function quantity(id){return lines.find(x=>x.variant_id===id)?.quantity||0;}
  function set(id,qty,stock){if(!idOK(id)||!Number.isInteger(qty)||qty<0||qty>MAX_QTY)return 'invalid';id=id.toLowerCase();const old=quantity(id);if(qty>old){if(!Number.isInteger(stock)||qty>stock)return 'stock';if(!old&&lines.length>=MAX_LINES)return 'limit';}save(qty===0?lines.filter(x=>x.variant_id!==id):old?lines.map(x=>x.variant_id===id?{variant_id:id,quantity:qty}:x):[...lines,{variant_id:id,quantity:qty}]);return 'ok';}
  reload();return {list,quantity,set,reload,persistent:()=>persistent};
 }
 function summarize(lines,details){let total=0,count=0,valid=true;const rows=lines.map(l=>{count+=l.quantity;const d=details.get(l.variant_id);const issue=!d?'missing':l.quantity>d.stock?'stock':null;if(issue)valid=false;else total+=d.price*l.quantity;return {...l,detail:d||null,issue};});return {rows,count,total:valid?total:null,valid};}
 const api={KEY,MAX_LINES,MAX_QTY,idOK,normalize,cents,row,create,summarize};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.ThunderCartCore=api;
})(typeof window!=='undefined'?window:globalThis);