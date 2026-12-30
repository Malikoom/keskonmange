// Garde l'appli utilisable sans réseau (en magasin). Les données, elles, sont gardées par la page.
const C='kkm-2',SHELL=['./','manifest.webmanifest','icon-192.png','icon-512.png'];
self.addEventListener('install',e=>e.waitUntil(caches.open(C).then(c=>c.addAll(SHELL)).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x.startsWith('kkm-')&&x!==C).map(x=>caches.delete(x)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{
  const q=e.request,u=new URL(q.url);if(q.method!=='GET')return;
  const font=/^fonts\.(googleapis|gstatic)\.com$/.test(u.hostname);
  if(u.origin!==location.origin&&!font)return;
  const key=q.mode==='navigate'?'./':q;
  e.respondWith((async()=>{
    const c=await caches.open(C),old=await c.match(key);
    if(font&&old)return old;
    const net=fetch(q).then(r=>{if(r.ok)c.put(key,r.clone());return r});
    if(!old)return net;
    // réseau d'abord, mais 3 secondes au plus
    return Promise.race([net.catch(()=>old),new Promise(r=>setTimeout(()=>r(old),3000))]);
  })());
});
