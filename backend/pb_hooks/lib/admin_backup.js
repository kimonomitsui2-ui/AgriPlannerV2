/// <reference path="../../pb_data/types.d.ts" />

var BACKUP_PREFIX = "agri_";
var SCHEDULED_PREFIX = "agri_scheduled_";
var RESTORE_MARKER = ".agri_pending_restore_audit.json";

function safeString(value,max){ return String(value||"").replace(/[\u0000-\u001f\u007f]/g," ").trim().slice(0,max||200); }
function safeBackupName(raw) {
  var name=String(raw||"").trim();
  if(!name||name.length>180)throw new BadRequestError("Invalid backup name.");
  if(name==="."||name===".."||name.indexOf("..")>=0)throw new BadRequestError("Invalid backup name.");
  if(name.indexOf("/")>=0||name.indexOf("\\")>=0||name.indexOf("\u0000")>=0)throw new BadRequestError("Invalid backup name.");
  if(!/^[A-Za-z0-9_.-]+\.zip$/i.test(name))throw new BadRequestError("Backup name must be a plain .zip filename.");
  return name;
}
function backupStamp(){ var d=new Date();function two(n){return String(n).padStart(2,"0");} return d.getUTCFullYear()+two(d.getUTCMonth()+1)+two(d.getUTCDate())+"_"+two(d.getUTCHours())+two(d.getUTCMinutes())+two(d.getUTCSeconds()); }
function generatedBackupName(prefix){ return prefix+backupStamp()+".zip"; }
function collisionSafeName(prefix){ var randomSuffix=Math.floor(Math.random()*1000000).toString().padStart(6,"0"); return generatedBackupName(prefix).replace(/\.zip$/i,"_"+randomSuffix+".zip"); }
function backupsRoot(){ return $app.dataDir()+"/backups"; }
function markerPath(){ return backupsRoot()+"/"+RESTORE_MARKER; }
function closeFs(fs){ try{ if(fs&&typeof fs.close==="function")fs.close(); }catch(_){} }
function listBackups(){
  var fs=$app.newBackupsFilesystem(); try{
    var raw=fs.list("")||[],out=[];
    for(var i=0;i<raw.length;i++){ var item=raw[i];if(!item)continue;var key=String(item.key||item.name||"");if(!key||key.indexOf("/")>=0||key.indexOf("\\")>=0)continue;if(key.toLowerCase().slice(-4)!==".zip")continue;if(key===RESTORE_MARKER)continue;var modified="";try{modified=item.modified.string();}catch(_){modified=String(item.modified||"");}out.push({name:key,key:key,size:item.size||0,modified:modified}); }
    out.sort((a,b)=>(b.modified||"").localeCompare(a.modified||"")||a.name.localeCompare(b.name));return out;
  }finally{closeFs(fs);}
}
function findBackup(name){ var safeName=safeBackupName(name);var list=listBackups();for(var i=0;i<list.length;i++)if(list[i].name===safeName)return list[i];return null; }
function safeFailure(err){ var name=err&&err.name?String(err.name):"backup_failed";name=name.replace(/[^A-Za-z0-9_.-]/g,"");return name||"backup_failed"; }
function auditFailure(event,action,reason,resourceId){ try{ require(__hooks+"/lib/audit.js").recordAudit({event:event||null,action:action,resource:"backup",resourceId:resourceId||"",outcome:"failure",failureReason:reason}); }catch(_){} }
function createBackupNamed(name,event,action,actorType,resourceId){
  var audit=require(__hooks+"/lib/audit.js"),safeName=safeBackupName(name);
  if(findBackup(safeName))throw new BadRequestError("A backup with this name already exists.");
  try{
    var ctx=null; try{ ctx = event && event.request && typeof event.request.context==="function" ? event.request.context() : null; }catch(_ctxErr){ ctx=null; }
    if(!ctx) throw new Error("backup_context_unavailable");
    $app.createBackup(ctx,safeName);var created=findBackup(safeName);
    audit.recordAudit({event:event||null,actorType:actorType||"admin",action:action||"backup.create",resource:"backup",resourceId:resourceId||safeName,changedFields:["name","size","created"],diffs:[]});
    return created||{name:safeName,key:safeName,size:0,modified:new Date().toISOString()};
  }catch(err){ auditFailure(event,(action||"backup.create")+"_failed",safeFailure(err),safeName);throw err; }
}
function scheduledBackup(){
  var name=collisionSafeName(SCHEDULED_PREFIX);createBackupNamed(name,null,"backup.create","system",name);
  var rawKeep=parseInt($os.getenv("AGRI_BACKUP_KEEP")||"14",10),keep=rawKeep>0?rawKeep:14;
  var scheduled=listBackups().filter(function(b){return b.name.indexOf(SCHEDULED_PREFIX)===0;}); // newest first
  var fs=$app.newBackupsFilesystem();try{ for(var j=keep;j<scheduled.length;j++){fs.delete(scheduled[j].name);require(__hooks+"/lib/audit.js").recordAudit({actorType:"system",action:"backup.prune",resource:"backup",resourceId:scheduled[j].name,changedFields:["name"],diffs:[]}); } }finally{closeFs(fs);}
}
module.exports={BACKUP_PREFIX:BACKUP_PREFIX,SCHEDULED_PREFIX:SCHEDULED_PREFIX,RESTORE_MARKER:RESTORE_MARKER,safeString:safeString,safeBackupName:safeBackupName,backupStamp:backupStamp,generatedBackupName:generatedBackupName,collisionSafeName:collisionSafeName,backupsRoot:backupsRoot,markerPath:markerPath,closeFs:closeFs,listBackups:listBackups,findBackup:findBackup,safeFailure:safeFailure,auditFailure:auditFailure,createBackupNamed:createBackupNamed,scheduledBackup:scheduledBackup};
