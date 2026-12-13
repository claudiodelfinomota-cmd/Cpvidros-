'use strict';
self.addEventListener('install',event=>{event.waitUntil(self.skipWaiting());});
self.addEventListener('activate',event=>{event.waitUntil(self.clients.claim());});
// Never cache application HTML, business data, credentials or API responses.
self.addEventListener('fetch',event=>{
 const r=event.request;
 if(r.method!=='GET'||r.mode!=='navigate'||new URL(r.url).origin!==self.location.origin)return;
 event.respondWith(fetch(r).catch(()=>new Response('<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>CPVIDROS — Sem conexão</title><body style="font:16px system-ui;padding:32px"><h1>CPVIDROS</h1><p>Sem conexão. Conecte-se à internet para acessar os dados da empresa.</p><a href="/">Tentar novamente</a></body></html>',{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'}})));
});