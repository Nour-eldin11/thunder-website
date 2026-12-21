/* Strict UTF-8 CSV codec, no third-party parser or spreadsheet formula execution. */
(function(root){
 'use strict';
 const columns=['product_code','name','description','category_slug','image_url','product_active','sku','size','price','stock_quantity','variant_active'];
 const dangerous=/^[\s]*[=+\-@]|^[\t\r\n]/;
 function protect(v){const s=String(v??'');return s.startsWith("'")||dangerous.test(s)?"'"+s:s;}
 function unprotect(s){return s.startsWith("'")&&(s[1]==="'"||dangerous.test(s.slice(1)))?s.slice(1):s;}
 function encode(rows,headers=columns){const quote=v=>'"'+protect(v).replaceAll('"','""')+'"';return '\uFEFF'+headers.map(quote).join(',')+'\r\n'+rows.map(r=>headers.map(k=>quote(r[k])).join(',')).join('\r\n')+(rows.length?'\r\n':'');}
 function parse(source){
  const s=source.replace(/^\uFEFF/,'');if(s.includes('\u0000'))throw Error('الملف ليس CSV بصيغة UTF-8.');
  const header=s.split(/\r?\n/,1)[0], delimiter=header.includes(';')&&!header.includes(',')?';':',';
  const records=[];let row=[],field='',quoted=false,closed=false;
  const cell=()=>{row.push(field);field='';closed=false;};
  const line=()=>{cell();if(row.some(x=>x.trim()!==''))records.push(row);row=[];if(records.length>1001)throw Error('الحد الأقصى 1000 صف بيانات.');};
  for(let i=0;i<s.length;i++){const ch=s[i];if(quoted){if(ch==='"'){if(s[i+1]==='"'){field+='"';i++;}else{quoted=false;closed=true;}}else field+=ch;continue;}
   if(ch===delimiter){cell();continue;}if(ch==='\n'||ch==='\r'){if(ch==='\r'&&s[i+1]==='\n')i++;line();continue;}
   if(closed)throw Error('صيغة علامات الاقتباس غير صحيحة.');
   if(ch==='"'){if(field!=='')throw Error('صيغة علامات الاقتباس غير صحيحة.');quoted=true;}else field+=ch;
  }
  if(quoted)throw Error('علامة اقتباس غير مغلقة.');if(field!==''||row.length||closed)line();
  const headers=(records.shift()||[]).map(s=>s.trim());if(headers.length!==columns.length||new Set(headers).size!==columns.length||columns.some(k=>!headers.includes(k)))throw Error('أسماء الأعمدة غير صحيحة. استخدم القالب كما هو.');
  if(!records.length)throw Error('الملف لا يحتوي على صفوف بيانات.');
  return records.map(cells=>{if(cells.length!==headers.length)return null;const obj={};headers.forEach((k,i)=>{const v=unprotect(cells[i]);obj[k]=k==='description'?v:v.trim();});return obj;});
 }
 const api={columns,encode,parse};if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.ThunderCSV=api;
})(typeof window!=='undefined'?window:globalThis);
