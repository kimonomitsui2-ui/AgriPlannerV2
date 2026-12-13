/// <reference path="../pb_data/types.d.ts" />

routerAdd("GET","/api/agri/backups",(e)=>{
  var roles=require(__hooks+"/lib/users_role.js"),backup=require(__hooks+"/lib/admin_backup.js");
  if(!roles.isAdmin(e)){backup.auditFailure(e,"backup.list_failed","forbidden");return e.json(403,{success:false,message:"Admins only."});}
  try{return e.json(200,{success:true,backups:backup.listBackups()});}catch(err){backup.auditFailure(e,"backup.list_failed",backup.safeFailure(err));return e.json(500,{success:false,message:"Could not list backups."});}
},$apis.requireAuth());

routerAdd("POST","/api/agri/backups",(e)=>{
  var roles=require(__hooks+"/lib/users_role.js"),backup=require(__hooks+"/lib/admin_backup.js");
  if(!roles.isAdmin(e)){backup.auditFailure(e,"backup.create_failed","forbidden");return e.json(403,{success:false,message:"Admins only."});}
  var name=backup.collisionSafeName("agri_backup_");
  try{var created=backup.createBackupNamed(name,e,"backup.create","admin",name);return e.json(200,{success:true,backup:created});}
  catch(_err){return e.json(500,{success:false,message:"Could not create backup."});}
},$apis.requireAuth());

routerAdd("GET","/api/agri/backups/{name}/download",(e)=>{
  var roles=require(__hooks+"/lib/users_role.js"),backup=require(__hooks+"/lib/admin_backup.js"),audit=require(__hooks+"/lib/audit.js");
  if(!roles.isAdmin(e)){backup.auditFailure(e,"backup.download_failed","forbidden");return e.json(403,{success:false,message:"Admins only."});}
  var name="";try{name=backup.safeBackupName(e.request.pathValue("name"));}catch(_){return e.json(400,{success:false,message:"Invalid backup name."});}
  if(!backup.findBackup(name)){backup.auditFailure(e,"backup.download_failed","not_found",name);return e.json(404,{success:false,message:"Backup not found."});}
  try{audit.recordAudit({event:e,action:"backup.download",resource:"backup",resourceId:name,changedFields:["name"],diffs:[]});}catch(_){}
  var fs=$app.newBackupsFilesystem();
  try{
    e.response.header().set("Content-Type","application/zip");e.response.header().set("Content-Disposition","attachment; filename=\""+name+"\"");e.response.header().set("Cache-Control","no-store");e.response.header().set("X-Content-Type-Options","nosniff");
    fs.serve(e.response,e.request,name,name);return;
  }catch(err){backup.auditFailure(e,"backup.download_failed",backup.safeFailure(err),name);return e.json(500,{success:false,message:"Could not download backup."});}
  finally{backup.closeFs(fs);}
},$apis.requireAuth());

routerAdd("POST","/api/agri/backups/{name}/restore",(e)=>{
  var roles=require(__hooks+"/lib/users_role.js"),backup=require(__hooks+"/lib/admin_backup.js"),audit=require(__hooks+"/lib/audit.js");
  if(!roles.isAdmin(e)){backup.auditFailure(e,"backup.restore_failed","forbidden");return e.json(403,{success:false,message:"Admins only."});}
  var name="";try{name=backup.safeBackupName(e.request.pathValue("name"));}catch(_){return e.json(400,{success:false,message:"Invalid backup name."});}
  var body=roles.requestBodyObj(e);
  if(body["confirmation"]!=="RESTORE"){backup.auditFailure(e,"backup.restore_failed","confirmation_required",name);return e.json(400,{success:false,message:"Type RESTORE to confirm irreversible restore."});}
  if(!backup.findBackup(name)){backup.auditFailure(e,"backup.restore_failed","not_found",name);return e.json(404,{success:false,message:"Backup not found."});}

  var safetyName=backup.collisionSafeName("pre_restore_"),actorId=e.auth?e.auth.id:"",actorEmail="",actorRole=e.auth?e.auth.getString("role"):"";
  try{actorEmail=e.auth?e.auth.email():"";}catch(_){}
  try{
    $app.createBackup(e.request.context(),safetyName);if(!backup.findBackup(safetyName))throw new Error("safety_backup_not_found");
    audit.recordAudit({event:e,action:"backup.restore_safety",resource:"backup",resourceId:safetyName,changedFields:["safetyBackup"],diffs:[]});
  }catch(_err){backup.auditFailure(e,"backup.restore_failed","safety_backup_failed",name);return e.json(500,{success:false,message:"Could not create safety backup; restore not started."});}

  try{
    var marker=JSON.stringify({action:"backup.restore",resource:"backup",resourceId:name,changedFields:["restoredBackup","safetyBackup"],diffs:[],outcome:"success",actorId:actorId,actorEmail:actorEmail,actorRole:actorRole,actorType:"admin",safetyBackup:safetyName});
    $os.mkdirAll(backup.backupsRoot(),511);$os.writeFile(backup.markerPath(),marker,438);
    audit.recordAudit({event:e,action:"backup.restore_requested",resource:"backup",resourceId:name,changedFields:["restoredBackup","safetyBackup"],diffs:[]});
  }catch(_err){backup.auditFailure(e,"backup.restore_failed","marker_failed",name);return e.json(500,{success:false,message:"Could not prepare restore."});}

  try{$app.restoreBackup(e.request.context(),name);}catch(err){try{$os.remove(backup.markerPath());}catch(_){}backup.auditFailure(e,"backup.restore_failed",backup.safeFailure(err),name);return e.json(500,{success:false,message:"Restore failed; safety backup was created. Server may require restart verification."});}
  e.json(200,{success:true,restoring:name,safetyBackup:safetyName,verifyRequired:true});return;
},$apis.requireAuth());

// Scheduled backups use PocketBase native Settings.Backups cron/cronMaxKeep
// (superuser Settings), which supplies a valid context internally. A custom
// cron createBackup has no request context in JSVM and is intentionally not
// used, to avoid unsafe null-context calls.

$app.onServe((e)=>{
  try{
    var backup=require(__hooks+"/lib/admin_backup.js"),audit=require(__hooks+"/lib/audit.js"),path=backup.markerPath(),raw=$os.readFile(path),text="";
    if(Array.isArray(raw)){var chunks=[];for(var i=0;i<raw.length;i++)chunks.push(String.fromCharCode(raw[i]));text=chunks.join("");}else text=String(raw||"");
    var marker=JSON.parse(text);if(marker&&marker.action)audit.recordAudit(marker);$os.remove(path);
  }catch(_){ /* no pending restore / never print backup contents or secrets */ }
  if(e&&typeof e.next==="function")e.next();
});
