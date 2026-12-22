/* Only the public Supabase key. Session scoped to the current browser tab.
 * Avoid third-party preview sites for administrative credentials.
 */
(() => {
 'use strict';
 if(!window.supabase?.createClient)return;
 const {url,publishableKey}=window.EliteStoreConfig||{};
 if(!url||!publishableKey)return;
 window.ThunderAdminAuth=window.supabase.createClient(url,publishableKey,{auth:{persistSession:true,storage:window.sessionStorage,storageKey:'elite-house-admin-session-v1',autoRefreshToken:true,detectSessionInUrl:false}});
})();
