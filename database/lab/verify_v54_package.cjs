"use strict";
// Verifica arquivos locais. Nao conecta ao Supabase, nao publica e nao grava dados comerciais.
const fs=require("node:fs"),assert=require("node:assert/strict"),{execFileSync}=require("node:child_process");
const manifest=JSON.parse(fs.readFileSync("database/lab/V54_MANIFESTO_ENTREGA.json","utf8"));
const git=(...args)=>execFileSync("git",args,{encoding:"utf8"}).trim();
assert.equal(manifest.status,"laboratorio-only");
assert.equal(manifest.base_commit,"6209a2860c6726e12b98f502073832b102c61bf6");
assert.equal(manifest.branch,"lab-v531-postgresql-gratuito");
for(const key of ["deploy","write","physical_release","automatic_send"])assert.equal(manifest.production[key],false);
assert.equal(JSON.parse(fs.readFileSync("vercel.json","utf8")).git.deploymentEnabled[manifest.branch],false);
assert(fs.readFileSync("CPVIDROS_V54_RC7_OFFLINE.html","utf8").includes("connect-src 'none'"));
const seen=new Set();
for(const {path,git_blob} of manifest.files){
 assert(!seen.has(path));seen.add(path);
 assert(/^[a-zA-Z0-9_.\/-]+$/.test(path)&&!path.startsWith("/")&&!path.split("/").includes(".."));
 assert(/^[0-9a-f]{40}$/.test(git_blob));
 assert.equal(git("rev-parse",manifest.base_commit+":"+path),git_blob,"Referencia divergente: "+path);
 assert.equal(git("hash-object","--",path),git_blob,"Arquivo divergente: "+path);
 console.log("OK integridade "+path);
}
// Nenhum arquivo anterior ao pacote pode ser modificado ou removido.
assert.equal(git("diff","--name-only","--diff-filter=DMRTUXB",manifest.base_commit,"--"),"","Arquivo da base alterado");
assert.equal(manifest.files.length,14);
console.log("PACOTE V54: 14/14 arquivos principais conferidos e base preservada. PUBLICACAO BLOQUEADA.");
