// Checkout gateway: no credentials or full request bodies are logged.
const allowedOrigins=new Set(["https://nour-eldin11.github.io","http://127.0.0.1:8000","http://localhost:8000"]);
const action="thunder_checkout";
const maxBody=32768;
const isProductionKey=(value:string)=>Boolean(value)&&!value.includes("00000000000000000000");
function env(){return {site:Deno.env.get("TURNSTILE_SITE_KEY")||"",secret:Deno.env.get("TURNSTILE_SECRET_KEY")||"",url:Deno.env.get("SUPABASE_URL")||"",role:Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")||""};}
function configured(c:ReturnType<typeof env>){return isProductionKey(c.site)&&isProductionKey(c.secret)&&!!c.url&&!!c.role;}
async function body(req:Request){const reader=req.body?.getReader();if(!reader)throw Error("invalid");let size=0;const chunks:Uint8Array[]=[];try{while(true){const {value,done}=await reader.read();if(done)break;size+=value.byteLength;if(size>maxBody)throw Error("large");chunks.push(value);}}finally{try{await reader.cancel();}catch{}}const bytes=new Uint8Array(size);let offset=0;for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.length;}return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(bytes));}
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get("origin")||"";
 const headers:Record<string,string>={"Content-Type":"application/json","Cache-Control":"no-store","Vary":"Origin","X-Content-Type-Options":"nosniff"};
 if(allowedOrigins.has(origin)){headers["Access-Control-Allow-Origin"]=origin;headers["Access-Control-Allow-Methods"]="GET, POST, OPTIONS";headers["Access-Control-Allow-Headers"]="content-type, apikey, authorization, x-client-info";}
 const json=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers});
 if(!allowedOrigins.has(origin))return json({code:"ORIGIN_DENIED"},403);
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers});
 const c=env();
 if(req.method==="GET")return json({configured:configured(c),site_key:configured(c)?c.site:null});
 if(req.method!=="POST")return json({code:"METHOD_NOT_ALLOWED"},405);
 if(!configured(c))return json({code:"CHECKOUT_NOT_CONFIGURED"},503);
 let b:Record<string,unknown>;try{b=await body(req);}catch{return json({code:"INVALID_BODY"},400);}
 if(!b||typeof b!=="object"||Array.isArray(b)||typeof b.token!=="string"||b.token.length<1||b.token.length>2048||!b.order||typeof b.order!=="object"||Array.isArray(b.order))return json({code:"INVALID_BODY"},400);
 const o=b.order as Record<string,unknown>;
 // Verify token first; validate expected hostname and action, not just success.
 try{
  const r=await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify",{method:"POST",body:new URLSearchParams({secret:c.secret,response:b.token}),signal:AbortSignal.timeout(8000)});
  if(!r.ok)return json({code:"CAPTCHA_UNAVAILABLE"},503);
  const v=await r.json();if(v.success!==true||v.hostname!==new URL(origin).hostname||v.action!==action)return json({code:"CAPTCHA_INVALID"},400);
 }catch{return json({code:"CAPTCHA_UNAVAILABLE"},503);}
 // Whitelist the exact RPC fields. The trusted service role never leaves this function.
 try{
  const payload={p_key:o.p_key,p_name:o.p_name,p_phone:o.p_phone,p_address:o.p_address,p_zone:o.p_zone,p_shipping_cents:o.p_shipping_cents,p_items:o.p_items};
  const r=await fetch(c.url+"/rest/v1/rpc/place_cod_order",{method:"POST",headers:{apikey:c.role,Authorization:"Bearer "+c.role,"Content-Type":"application/json",Accept:"application/json"},body:JSON.stringify(payload),signal:AbortSignal.timeout(12000)});
  const result=await r.json();
  if(!r.ok){const code=["P6001","P6002","P6003","P6004","P6005"].includes(result?.code)?result.code:"ORDER_UNCERTAIN";return json({code},code==="ORDER_UNCERTAIN"?503:400);}
  if(typeof result?.order_number!=="string"||!Number.isFinite(Number(result.total)))return json({code:"ORDER_UNCERTAIN"},503);
  return json({order_number:result.order_number,subtotal:result.subtotal,shipping_cost:result.shipping_cost,total:result.total});
 }catch{return json({code:"ORDER_UNCERTAIN"},503);}
});