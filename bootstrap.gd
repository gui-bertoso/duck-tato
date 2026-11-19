extends SceneTree
func _init():
 call_deferred("start_bot")
func start_bot():
 var bot = load(OS.get_environment("BROTATO_BOT_ROOT").plus_file("bot.gd")).new()
 get_root().add_child(bot)
 change_scene(get_root().get_node("MenuData").title_screen_scene)
