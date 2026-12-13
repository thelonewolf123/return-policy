extends Node
## Global signal bus. Nothing here holds state.

signal game_started(new_game: bool)
signal player_damaged(amount: float, health: float, maximum: float)
signal player_died
signal player_healed
signal fury_changed(value: float, maximum: float)
signal mana_changed(value: float, maximum: float)
signal ascension_changed(active: bool)
signal health_changed(value: float, maximum: float)
signal miracle_cast(miracle_id: String)
signal miracle_unlocked(miracle_id: String)
signal miracle_cooldown(slot: int, ratio: float)
signal miracle_selected(slot: int)
## World damage: emitted after Game.reset() (fresh = true) and load_game().
signal world_state_loaded(fresh: bool)
signal world_damage_changed
signal boss_started(boss: Node3D, title: String, subtitle: String)
signal boss_health_changed(current: float, maximum: float, phase: int)
signal boss_phase_changed(phase: int)
signal boss_ended
signal boss_cancelled
signal enemy_died(kind: String)
signal prompt_changed(text: String)
signal toast(text: String)
signal shrine_attuned(shrine_id: String)
signal npc_talked(npc_id: String)
signal chapter_complete_ui
signal dialogue_started
signal dialogue_ended
signal hurt_flash(strength: float)
signal shake(strength: float)
signal lock_target_changed(target: Node3D)
signal chapter_complete
