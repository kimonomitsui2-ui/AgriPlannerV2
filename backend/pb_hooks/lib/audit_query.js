/// <reference path="../../pb_data/types.d.ts" />

function auditPayload(rec) {
  var diffs = rec.getRaw("diffs") || rec.get("diffs") || [];
  if (typeof diffs === "string") { try { diffs = JSON.parse(diffs); } catch (_) { diffs = []; } }
  if (!Array.isArray(diffs)) diffs = [];
  return {
    id: rec.id,
    created: rec.getString("created"),
    actorId: rec.getString("actorId"),
    actorEmail: rec.getString("actorEmail"),
    actorRole: rec.getString("actorRole"),
    actorType: rec.getString("actorType"),
    action: rec.getString("action"),
    resource: rec.getString("resource"),
    resourceId: rec.getString("resourceId"),
    farmId: rec.getString("farmId"),
    changedFields: rec.getStringSlice("changedFields"),
    diffs: diffs,
    outcome: rec.getString("outcome"),
    failureReason: rec.getString("failureReason"),
    requestId: rec.getString("requestId"),
  };
}
function queryString(e, key) { try { return String((e.requestInfo().query || {})[key] || ""); } catch (_) { return ""; } }
function filteredAuditLogs(e) {
  var action=queryString(e,"action"), resource=queryString(e,"resource"), actor=queryString(e,"actor"), outcome=queryString(e,"outcome");
  var since=queryString(e,"since"), until=queryString(e,"until"), search=queryString(e,"search").toLowerCase();
  var sinceUnix=since ? Math.floor(new Date(since).getTime()/1000) : 0, untilUnix=until ? Math.floor(new Date(until).getTime()/1000) : 0;
  var all=$app.findAllRecords("audit_logs"), logs=[];
  for(var i=0;i<all.length;i++){
    var p=auditPayload(all[i]);
    if(action && p.action!==action) continue; if(resource && p.resource!==resource) continue; if(outcome && p.outcome!==outcome) continue;
    if(actor && p.actorId!==actor && p.actorEmail!==actor) continue;
    var createdUnix=all[i].getDateTime("created").unix(); if(sinceUnix>0&&createdUnix<sinceUnix)continue; if(untilUnix>0&&createdUnix>untilUnix)continue;
    if(search){ var haystack=[p.actorEmail,p.action,p.resource,p.resourceId,p.farmId,p.changedFields.join(" "),p.failureReason].join(" ").toLowerCase(); if(haystack.indexOf(search)<0)continue; }
    logs.push(p);
  }
  logs.sort((a,b)=>(b.created||"").localeCompare(a.created||"")); return logs;
}
function retentionDays(){ var raw=parseInt($os.getenv("AUDIT_RETENTION_DAYS")||"90",10); return raw>0?raw:90; }
function archiveOnPurge(){ return String($os.getenv("AUDIT_ARCHIVE_ON_PURGE")||"").toLowerCase()==="true"; }
function backupStamp(){ var d=new Date(); function two(n){return String(n).padStart(2,"0");} return d.getUTCFullYear()+two(d.getUTCMonth()+1)+two(d.getUTCDate())+"_"+two(d.getUTCHours())+two(d.getUTCMinutes())+two(d.getUTCSeconds()); }
function purgeExpiredAudit(){
  var audit=require(__hooks+"/lib/audit.js"), days=retentionDays(), cutoff=Math.floor(Date.now()/1000)-days*86400;
  var all=$app.findAllRecords("audit_logs"), expired=[];
  for(var i=0;i<all.length;i++){ var created=all[i].getDateTime("created").unix(); if(created>0&&created<cutoff)expired.push(all[i]); }
  if(expired.length===0)return;
  if(archiveOnPurge()){ audit.recordAudit({actorType:"system",action:"audit.archive_failed",resource:"audit_logs",changedFields:["archive"],diffs:[],outcome:"failure",failureReason:"backup_context_unavailable"}); return; }
  for(var j=0;j<expired.length;j++)$app.delete(expired[j]);
  audit.recordAudit({actorType:"system",action:"system.audit_retention_purge",resource:"audit_logs",changedFields:["created"],diffs:[]});
}
module.exports={auditPayload:auditPayload,queryString:queryString,filteredAuditLogs:filteredAuditLogs,purgeExpiredAudit:purgeExpiredAudit,retentionDays:retentionDays};
