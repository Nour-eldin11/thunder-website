/* Public catalog client: safe publishable key only. No service-role credentials. */
(() => {
  'use strict';
  const {url:URL_BASE,publishableKey:KEY,checkoutFunction}=window.EliteStoreConfig||{};
  if(!URL_BASE||!KEY||!checkoutFunction){window.ThunderCatalogApi=Object.freeze({read:async()=>{throw Error('Store not configured');}});return;}
  async function read(table, params, signal) {
    if (!['categories','products','product_variants','shipping_zones'].includes(table)) throw new Error('Unsupported catalog table');
    const url = new URL('/rest/v1/' + table, URL_BASE);
    for (const [name,value] of Object.entries(params)) url.searchParams.set(name,String(value));
    const response = await fetch(url,{headers:{apikey:KEY,Accept:'application/json'},signal,cache:'no-store'});
    if (!response.ok) throw new Error('Catalog API request failed: '+response.status);
    const rows = await response.json();
    if (!Array.isArray(rows)) throw new Error('Unexpected catalog response');
    return rows;
  }
  async function rpc(name,payload,signal){
    if(!['checkout_available'].includes(name))throw Error('Unsupported RPC');
    const response=await fetch(new URL('/rest/v1/rpc/'+name,URL_BASE),{method:'POST',headers:{apikey:KEY,Accept:'application/json','Content-Type':'application/json'},body:JSON.stringify(payload),signal,cache:'no-store'});
    const result=await response.json();
    if(!response.ok){const err=Error('Checkout request failed');err.code=result?.code;throw err;}
    return result;
  }
  async function gateway(method,payload,signal){
    const response=await fetch(new URL('/functions/v1/'+checkoutFunction,URL_BASE),{method,headers:{apikey:KEY,Accept:'application/json',...(method==='POST'?{'Content-Type':'application/json'}:{})},...(method==='POST'?{body:JSON.stringify(payload)}:{}),signal,cache:'no-store'});
    const result=await response.json();
    if(!response.ok){const err=Error('Checkout gateway failed');err.code=result?.code;throw err;}
    return result;
  }
  window.ThunderCatalogApi=Object.freeze({read,rpc,checkoutConfig:signal=>gateway('GET',null,signal),placeOrder:(order,token,signal)=>gateway('POST',{order,token},signal)});
})();
