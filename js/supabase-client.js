/* Public catalog client: safe publishable key only. No service-role credentials. */
(() => {
  'use strict';
  const URL_BASE = "https://abccbshcdbdjhrcegxfh.supabase.co";
  const KEY = "sb_publishable_sF4mawFPGN23YQenNeFBrw_A5j2JjAD";
  async function read(table, params, signal) {
    if (!['categories','products','product_variants'].includes(table)) throw new Error('Unsupported catalog table');
    const url = new URL('/rest/v1/' + table, URL_BASE);
    for (const [name,value] of Object.entries(params)) url.searchParams.set(name,String(value));
    const response = await fetch(url,{headers:{apikey:KEY,Accept:'application/json'},signal,cache:'no-store'});
    if (!response.ok) throw new Error('Catalog API request failed: '+response.status);
    const rows = await response.json();
    if (!Array.isArray(rows)) throw new Error('Unexpected catalog response');
    return rows;
  }
  window.ThunderCatalogApi=Object.freeze({read});
})();
