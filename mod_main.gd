extends Node
var bot
func _ready():
 call_deferred("initialize_bot")
func initialize_bot():
 if get_tree().get_root().has_node("BrotatoBot"): return
 bot = load(get_script().resource_path.get_base_dir().plus_file("bot.gd")).new()
 bot.name = "BrotatoBot"
 bot.workshop = true
 bot.resource_root = get_script().resource_path.get_base_dir()
 get_tree().get_root().add_child(bot)
 bot.menu.hide()
 ModLoaderLog.info("Ready. F6: menu, F7: developer view, F8: pause/resume.","Patolizo-BrotatoBot")
func _disable():
 if is_instance_valid(bot):
  bot.stop_bot()
  bot.queue_free()
