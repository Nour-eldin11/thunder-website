/* Only the public Supabase key. Session scoped to the current browser tab.
 * Avoid third-party preview sites for administrative credentials.
 */
(() => {
 'use strict';
 if(!window.supabase?.createClient)return;
 window.ThunderAdminAuth=window.supabase.createClient("https://abccbshcdbdjhrcegxfh.supabase.co","sb_publishable_sF4mawFPGN23YQenNeFBrw_A5j2JjAD",{auth:{persistSession:true,storage:window.sessionStorage,storageKey:'thunder-admin-session-v1',autoRefreshToken:true,detectSessionInUrl:false}});
})();
