extends SceneTree

# ==============================================================================
# BrotatoBot - Standalone CLI Bootstrapper
# ==============================================================================
# Injected via the Godot command line (--script bootstrap.gd) to start the
# bot in isolated multi-window Linux sessions without requiring ModLoader.


func _init() -> void:
    call_deferred("start_bot")


func start_bot() -> void:
    var bot_root: String = OS.get_environment("BROTATO_BOT_ROOT")
    var bot_script = load(bot_root.plus_file("bot.gd"))
    var bot_instance = bot_script.new()

    get_root().add_child(bot_instance)
    change_scene(get_root().get_node("MenuData").title_screen_scene)
