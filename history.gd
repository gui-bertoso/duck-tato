extends Reference
# One file per process: no shared writes or external runtime required.
var enabled = false
var directory = "user://brotato_bot_history"
var file_path = ""
var goals = {}
var current_id = ""
var pending = false
var active = false
var completed = false
func initialize(workshop, testing):
 enabled = workshop and not testing
 if not enabled: return
 var d = Directory.new()
 if d.make_dir_recursive(directory) != OK:
  enabled = false
  return
 file_path = directory.plus_file("%d-%d.json" % [OS.get_unix_time(),OS.get_process_id()])
func prepare(id):
 current_id = id
 pending = true
 active = false
 completed = false
func enter_wave():
 if not pending: return
 pending = false
 active = true
 if not goals.has(current_id): goals[current_id] = {"id":current_id,"attempts":0,"failed":0,"wins":0,"completion_attempts":[]}
 goals[current_id].attempts += 1
 save()
func fail():
 if not active: return
 goals[current_id].failed += 1
 active = false
 save()
func win():
 if not active: return
 goals[current_id].wins += 1
 active = false
 save()
func complete():
 if pending or completed or not goals.has(current_id): return
 completed = true
 active = false
 goals[current_id].completion_attempts.append(goals[current_id].attempts)
 save()
func save():
 if not enabled or file_path == "": return
 var file = File.new()
 if file.open(file_path + ".tmp",File.WRITE) != OK: return
 file.store_string(JSON.print({"version":1,"goals":goals}))
 file.close()
 var d = Directory.new()
 d.rename(file_path + ".tmp",file_path)
func rows():
 var combined = {}
 var d = Directory.new()
 if d.open(directory) != OK: return []
 d.list_dir_begin(true,true)
 var names = []
 var name = d.get_next()
 while name != "":
  if name.ends_with(".json") and not d.current_is_dir(): names.append(name)
  name = d.get_next()
 d.list_dir_end()
 names.sort()
 for entry in names:
  var file = File.new()
  if file.open(directory.plus_file(entry),File.READ) != OK: continue
  var parsed = JSON.parse(file.get_as_text())
  file.close()
  if parsed.error != OK or not parsed.result is Dictionary or parsed.result.get("version",0) != 1: continue
  for id in parsed.result.get("goals",{}):
   var row = parsed.result.goals[id]
   if not row is Dictionary or not row.has("attempts") or not row.has("completion_attempts"): continue
   if not combined.has(id): combined[id] = {"id":id,"attempts":0,"failed":0,"wins":0,"completion_attempts":[]}
   var total = combined[id]
   for attempt in row.completion_attempts: total.completion_attempts.append(total.attempts + attempt)
   total.attempts += row.attempts
   total.failed += row.get("failed",0)
   total.wins += row.get("wins",0)
 return combined.values()
