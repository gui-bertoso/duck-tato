extends Reference

# ==============================================================================
# BrotatoBot - Objective Strategies & Achievement Progress Tracking
# ==============================================================================
# Encapsulates achievement catalog criteria and custom behaviors required to
# complete complex challenges (e.g. recycling weapons, combining tiers, quitting
# and resuming during wave timer, deliberately taking damage, or hoarding gold).

var challenge = null
var id: String = ""
var hourglass_returned: bool = false


# ------------------------------------------------------------------------------
# Configuration & State
# ------------------------------------------------------------------------------

func configure(value) -> void:
    challenge = value
    id = "" if value == null else value.my_id
    hourglass_returned = false


func completed(c) -> bool:
    return (
        ChallengeService.is_challenge_completed(c.my_id_hash)
        or (Platform.get_type() == PlatformType.STEAM and Platform.is_challenge_completed(c.my_id))
    )


func kind(c) -> String:
    if c.description == "CHAL_CHARACTER_DESC":
        return "character"
    if c.my_id.begins_with("chal_difficulty_") or c.my_id in ["chal_candy_bag", "chal_banned_items", "chal_uncorrupted"]:
        return "conditional win"
    if c.my_id in ["chal_advanced_technology", "chal_magic_and_machinery", "chal_doc_moth"]:
        return "combined stats"
    if c.stat != "":
        return "stat"
    if c.my_id in ["chal_recycling", "chal_baited", "chal_scavenger", "chal_experimentation", "chal_bourgeoisie", "chal_bonk_dog", "chal_catling_gun", "chal_bot_o_mine", "chal_blazemander", "chal_turrets"]:
        return "inventory"
    if c.my_id == "chal_hourglass":
        return "menu and resume"
    if c.my_id == "chal_paws_n_claws":
        return "prerequisites"
    return "in-run action"


# ------------------------------------------------------------------------------
# Character Recommendations & Synergies
# ------------------------------------------------------------------------------

func recommended_characters() -> Array:
    if id.begins_with("chal_difficulty_") or id in ["chal_candy_bag", "chal_banned_items"]:
        return ["character_well_rounded", "character_knight"]

    if challenge != null and challenge.description == "CHAL_CHARACTER_DESC":
        return [id.replace("chal_", "character_")]

    match id:
        "chal_hoarder":
            return ["character_saver", "character_pacifist"]
        "chal_turrets", "chal_bot_o_mine":
            return ["character_engineer"]
        "chal_forest", "chal_lumberjack", "chal_fruit_basket", "chal_hungry":
            return ["character_explorer", "character_lucky", "character_well_rounded"]
        "chal_medicine", "chal_doc_moth":
            return ["character_doctor", "character_sick"]
        "chal_fireworks", "chal_giant_slayer", "chal_overkill":
            return ["character_artificer", "character_ranger"]
        "chal_will_o_the_wisp", "chal_barbecue", "chal_blazemander":
            return ["character_mage"]
        "chal_student", "chal_fast_learner":
            return ["character_mutant"]
        "chal_bourgeoisie":
            return ["character_king", "character_well_rounded"]
        "chal_recycling", "chal_scavenger":
            return ["character_entrepreneur", "character_well_rounded"]
        "chal_experimentation":
            return ["character_well_rounded", "character_multitasker"]
        "chal_lootworm":
            return ["character_ranger"]
        "chal_bonk_dog":
            return ["character_brawler", "character_well_rounded"]
        "chal_catling_gun", "chal_cautious":
            return ["character_ranger"]
        "chal_reckless", "chal_rookie", "chal_jellyshield":
            return ["character_well_rounded"]

    if challenge != null:
        match challenge.stat:
            "stat_harvesting":
                return ["character_farmer"]
            "stat_speed":
                return ["character_old"] if challenge.value < 0 else ["character_speedy"]
            "stat_dodge":
                return ["character_ghost"]
            "stat_lifesteal":
                return ["character_sick", "character_doctor"]
            "stat_range":
                return ["character_hunter", "character_ranger"]
            "stat_max_hp":
                return ["character_chunky"]

    return []


func scaling_goal() -> String:
    match id:
        "chal_bonk_dog":
            return "stat_melee_damage"
        "chal_catling_gun":
            return "stat_ranged_damage"
        "chal_bot_o_mine":
            return "stat_engineering"
        "chal_blazemander":
            return "stat_elemental_damage"
    return ""


# ------------------------------------------------------------------------------
# Build & Item Scoring Weights
# ------------------------------------------------------------------------------

func stat_bonus(key: String) -> float:
    if challenge == null:
        return 0.0

    var bonus: float = 0.0

    if challenge.stat == key:
        bonus += 25.0 if challenge.value >= 0 else -25.0

    if id == "chal_doc_moth" and key in ["stat_hp_regeneration", "stat_lifesteal"]:
        bonus += 25.0

    if id == "chal_medicine" and key in ["stat_max_hp", "stat_hp_regeneration", "stat_lifesteal"]:
        bonus += 12.0

    if id in ["chal_giant_slayer", "chal_fireworks", "chal_overkill"] and key in ["stat_percent_damage", "stat_attack_speed", "stat_crit_chance"]:
        bonus += 10.0

    if id in ["chal_student", "chal_fast_learner"] and key == "xp_gain":
        bonus += 25.0

    if id in ["chal_fruit_basket", "chal_hungry", "chal_herbalist"] and key in ["stat_luck", "consumables_more"]:
        bonus += 8.0

    if id == "chal_forest" and key == "trees":
        bonus += 80.0

    if id == "chal_lumberjack" and key in ["trees", "tree_dmg"]:
        bonus += 30.0

    if id == "chal_uncorrupted" and key == "stat_curse":
        bonus -= 35.0

    if id == "chal_reckless" and key in ["stat_hp_regeneration", "stat_lifesteal", "consumables_heal_more"]:
        bonus -= 40.0

    return bonus


func item_bonus(item, index: int) -> float:
    var bonus: float = 0.0

    if item is WeaponData:
        var weapons: Array = RunData.get_player_weapons(index)
        var scale: String = scaling_goal()

        if scale != "":
            var fits: bool = false
            for entry in item.stats.scaling_stats:
                var key = Keys.hash_to_string.get(entry[0], "") if entry[0] is int else str(entry[0])
                if key == scale:
                    fits = true
            bonus += 300.0 if fits else -1000.0

        if id == "chal_experimentation":
            var exists: bool = false
            for weapon in weapons:
                if weapon.weapon_id == item.weapon_id:
                    exists = true
            bonus += -1000.0 if exists else 450.0

        if id == "chal_bourgeoisie":
            bonus += float(item.tier) * 100.0
            for weapon in weapons:
                if weapon.my_id == item.my_id:
                    bonus += 180.0

        if id == "chal_recycling" and weapons.size() >= 3:
            bonus += 180.0

        if id in ["chal_will_o_the_wisp", "chal_barbecue"]:
            bonus += 300.0 if item.weapon_id in ["weapon_flamethrower", "weapon_wand", "weapon_torch"] else -60.0

        if id == "chal_fireworks":
            bonus += 300.0 if item.weapon_id in ["weapon_shredder", "weapon_rocket_launcher", "weapon_nuclear_launcher", "weapon_plank"] else 0.0

        if id == "chal_forest":
            bonus += -1500.0 if item.weapon_id in ["weapon_shredder", "weapon_rocket_launcher", "weapon_nuclear_launcher", "weapon_plank", "weapon_flamethrower", "weapon_shotgun"] else 0.0

    if item is ItemData:
        if id == "chal_baited" and item.my_id == "item_bait":
            bonus += 600.0

        if id == "chal_scavenger" and item.tier == Tier.COMMON:
            var owned: bool = false
            for old in RunData.get_player_items(index):
                if old.my_id == item.my_id:
                    owned = true
            bonus += 220.0 if not owned else -80.0

    for effect in item.effects:
        var key: String = effect.key
        if key == "structures" and id in ["chal_turrets", "chal_advanced_technology", "chal_magic_and_machinery"]:
            bonus += 350.0
        if key == "trees" and id == "chal_forest":
            bonus += 500.0
        if id in ["chal_will_o_the_wisp", "chal_barbecue"] and ("burn" in key or "burn" in effect.custom_key):
            bonus += 100.0
        if id == "chal_fireworks" and ("explos" in key or "explos" in effect.custom_key):
            bonus += 150.0

    return bonus


func keep_gold(index: int) -> bool:
    if id != "chal_hoarder":
        return false
    return RunData.get_player_weapons(index).size() >= 4 and RunData.current_wave >= 5


func pickup_mode() -> String:
    if id == "chal_lootworm":
        return "leave_gold"
    if id == "chal_reckless":
        return "no_healing"
    if id in ["chal_fruit_basket", "chal_hungry", "chal_herbalist"]:
        return "all_fruit"
    return "normal"


# ------------------------------------------------------------------------------
# In-Game Progress Inspection
# ------------------------------------------------------------------------------

func progress(index: int, main = null) -> String:
    if challenge == null:
        return "Win with this character"

    if challenge.description == "CHAL_CHARACTER_DESC" or id.begins_with("chal_difficulty_") or id in ["chal_candy_bag", "chal_banned_items"]:
        return challenge.get_description_text()

    if id == "chal_hourglass":
        return "Run resumed" if hourglass_returned else "Quit and resume in the last 5s after wave 2"

    if id in ["chal_advanced_technology", "chal_magic_and_machinery"]:
        return "Stat %.0f/%.0f · Structures %d/%d" % [
            Utils.get_stat(challenge.stat_hash, index),
            challenge.value,
            RunData.get_player_effect(Keys.structures_hash, index).size(),
            int(challenge.additional_args[0])
        ]

    if id == "chal_doc_moth":
        return "Regeneration %.0f/%.0f · Life steal %.0f/%.0f" % [
            Utils.get_stat(Keys.stat_hp_regeneration_hash, index),
            challenge.value,
            Utils.get_stat(Keys.stat_lifesteal_hash, index),
            challenge.value
        ]

    if id == "chal_paws_n_claws":
        return "Complete the five weapon and material objectives"

    var value: float = 0.0
    var data = RunData.players_data[index] if RunData.get_player_count() > index else null

    if challenge.stat != "" and data != null:
        value = Utils.get_stat(challenge.stat_hash, index)
    elif id.begins_with("chal_survivor_"):
        value = float(ProgressData.data.enemies_killed)
    elif id.begins_with("chal_gatherer_"):
        value = float(ProgressData.data.materials_collected)
    elif id == "chal_lumberjack":
        value = float(ProgressData.data.trees_killed)
    elif id == "chal_fruit_basket":
        value = float(ProgressData.data.fruit_eaten_full_hp)
    elif data != null:
        match id:
            "chal_hoarder":
                value = float(data.gold)
            "chal_recycling":
                value = float(data.chal_recycling_current)
            "chal_hungry", "chal_herbalist":
                value = float(data.consumables_picked_up_this_run)
            "chal_student", "chal_fast_learner":
                value = float(data.current_level)
            "chal_will_o_the_wisp":
                value = float(data.chal_will_o_the_wisp)
            "chal_baited":
                for item in data.items:
                    if item.my_id == "item_bait":
                        value += 1.0
            "chal_scavenger":
                var unique: Dictionary = {}
                for item in data.items:
                    if item.tier == Tier.COMMON:
                        unique[item.my_id] = true
                value = float(unique.size())
            "chal_experimentation":
                var unique: Dictionary = {}
                for weapon in data.weapons:
                    unique[weapon.weapon_id] = true
                value = float(unique.size())
            "chal_bonk_dog", "chal_catling_gun", "chal_bot_o_mine", "chal_blazemander":
                for weapon in data.weapons:
                    for entry in weapon.stats.scaling_stats:
                        var key = Keys.hash_to_string.get(entry[0], "") if entry[0] is int else str(entry[0])
                        if key == scaling_goal():
                            value += 1.0
                            break
            "chal_bourgeoisie":
                for weapon in data.weapons:
                    if weapon.tier >= Tier.LEGENDARY:
                        value += 1.0

    if main != null and main.has_method("_get_live_players"):
        match id:
            "chal_turrets":
                value = float(main._entity_spawner.turrets.size())
            "chal_forest":
                value = float(main._entity_spawner.neutrals.size())
            "chal_medicine":
                for player in main._get_live_players():
                    value = float(player._total_healed_this_wave)
            "chal_reckless":
                for player in main._get_live_players():
                    value = float(player.current_stats.health)
            "chal_jellyshield":
                for player in main._get_live_players():
                    value = float(player._chal_jellyshield)
            "chal_barbecue":
                value = float(RunData.current_burning_enemies)
            "chal_lootworm":
                for gold in main._active_golds:
                    if is_instance_valid(gold):
                        value += float(gold.value)

    return "%s · %.0f / %.0f" % [kind(challenge), value, challenge.value]


# ------------------------------------------------------------------------------
# Custom Scripted Objective Actions
# ------------------------------------------------------------------------------

func find_method(node: Node, method: String) -> Node:
    if node.has_method(method):
        return node
    for child in node.get_children():
        var found = find_method(child, method)
        if found != null:
            return found
    return null


func actions(bot: Node, scene: Node) -> bool:
    # Hourglass: Quit during the last seconds of wave 2 and resume from title
    if id == "chal_hourglass":
        if (
            scene.has_method("_get_live_players")
            and RunData.current_wave > 2
            and is_instance_valid(RunData.wave_timer)
            and RunData.wave_timer.time_left < challenge.value
            and RunData.wave_timer.time_left > 0.0
        ):
            var pause = find_method(scene, "on_resume_button_pressed")
            if pause != null:
                pause.pause(0)
                pause._menus.on_quit_button_pressed()
                pause._menus._menu_confirm._on_ConfirmButton_pressed()
                hourglass_returned = true
                print("BOT_OBJECTIVE_ACTION hourglass return")
                return true

        if hourglass_returned and scene.filename.ends_with("title_screen.tscn"):
            var resume = find_method(scene, "_on_ContinueButton_pressed")
            if resume != null:
                resume._on_ContinueButton_pressed()
                print("BOT_OBJECTIVE_ACTION hourglass resume")
                return true

    # Shop actions: recycling / combining for specific challenge requirements
    if scene.has_method("_get_shop_items_container"):
        var weapons: Array = RunData.get_player_weapons(0)

        if id == "chal_recycling" and weapons.size() >= 4:
            var worst = weapons[0]
            for weapon in weapons:
                if bot.score_item(weapon, 0) < bot.score_item(worst, 0):
                    worst = weapon
            print("BOT_OBJECTIVE_ACTION recycle ", worst.my_id)
            scene._on_item_discard_button_pressed(worst, 0)
            return true

        if id == "chal_bourgeoisie":
            for i in range(weapons.size()):
                for j in range(i + 1, weapons.size()):
                    if weapons[i].my_id == weapons[j].my_id and weapons[i].upgrades_into != null:
                        scene._on_item_combine_button_pressed(weapons[i], 0)
                        print("BOT_OBJECTIVE_ACTION combine")
                        return true

    return false
