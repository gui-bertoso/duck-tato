extends SceneTree
func _init():
 call_deferred("check")
func check():
 yield(create_timer(3.0),"timeout")
 var result = {"appid":1942280,"checked_at":OS.get_unix_time(),"verified":false,"all_completed":false,"pending":[],"total":0}
 if Engine.has_singleton("Steam"):
  var steam=Engine.get_singleton("Steam")
  if steam.has_method("getNumAchievements") and steam.has_method("getAchievementName") and steam.loggedOn():
   result["steam_id"]=str(steam.getSteamID())
   result.total=steam.getNumAchievements()
   var valid = result.total > 0
   for i in range(result.total):
    var id=steam.getAchievementName(i)
    var achievement=steam.getAchievement(id)
    if not achievement.has("achieved") or (achievement.has("ret") and not achievement.ret): valid=false
    if not achievement.get("achieved",false): result.pending.append(id)
   result.verified=valid
   result.all_completed=valid and result.pending.empty()
 var file=File.new()
 if file.open(OS.get_environment("BROTATO_CHECKPOINT"),File.WRITE)==OK:
  file.store_string(JSON.print(result,"  "))
  file.close()
 print("STEAM_CHECKPOINT verified=",result.verified," total=",result.total," pending=",result.pending.size())
 quit()
