extends Node

# ==============================================================================
# BrotatoBot - ModLoader Entry Point
# ==============================================================================
# Integrates the autonomous bot with the Brotato ModLoader framework.
# Handles initialization, root node attachment, and clean teardown.

const MOD_NAME: String = "Patolizo-BrotatoBot"

var bot: Node = null


func _ready() -> void:
    call_deferred("initialize_bot")


func initialize_bot() -> void:
    if get_tree().get_root().has_node("BrotatoBot"):
        return

    var script_dir: String = get_script().resource_path.get_base_dir()
    var i18n_script = load(script_dir.plus_file("i18n.gd"))
    if i18n_script:
        i18n_script.register()

    var bot_script = load(script_dir.plus_file("bot.gd"))
    
    bot = bot_script.new()
    bot.name = "BrotatoBot"
    bot.workshop = true
    bot.resource_root = script_dir

    get_tree().get_root().add_child(bot)
    bot.menu.hide()

    ModLoaderLog.info(
        "duck-tato ready. Press F6 for Menu, F7 for Developer View, F8 to Pause/Resume.",
        MOD_NAME
    )


func _disable() -> void:
    if is_instance_valid(bot):
        bot.stop_bot()
        bot.queue_free()
