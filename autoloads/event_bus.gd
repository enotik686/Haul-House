extends Node
## Global signal hub. Systems emit and listen here instead of holding
## references to each other. Signals are declared here and emitted elsewhere,
## hence the unused_signal suppression.
@warning_ignore_start("unused_signal")

# Shift flow
signal shift_started(house: HouseData)
signal shift_ended(result: ShiftResult)
signal shift_time_changed(time_left: float)

# Carry
signal item_grabbed(item_id: int, mover_id: int, grip: int)
signal item_released(item_id: int, mover_id: int)
signal item_damaged(item_id: int, amount: float, integrity: float)
signal item_delivered(item_id: int, value: int)
signal grip_broken(item_id: int)

# Noise. `amount` is how much the sound added; `loud` sounds reset decay and show a ring.
# `kind` (step, drag, impact, land, spill, chime, creak, bump, catch, voice) lets a
# monster hear some sounds more than others (MonsterData.noise_multipliers).
signal noise_emitted(amount: float, position: Vector2, loud: bool, kind: StringName)
signal noise_changed(level: float)
signal house_creaked(position: Vector2)

# Monster
signal monster_woke(position: Vector2)
signal monster_left(position: Vector2)
signal mover_caught(mover_id: int, position: Vector2)

# Money
signal money_changed(amount: int)

# Settings
signal settings_changed

# Network session (NetService)
signal net_peer_joined(peer_id: int)
signal net_peer_left(peer_id: int)
signal net_connected
signal net_failed
signal net_closed

# Steam lobbies (SteamService)
signal steam_lobby_created(lobby_id: int)
signal steam_lobby_joined(lobby_id: int, is_owner: bool)
signal steam_lobby_members_changed(lobby_id: int)
signal steam_lobby_failed
## A friend invited us into their lobby (Steam invite): the popup asks.
signal steam_invite_received(friend_id: int, lobby_id: int)

@warning_ignore_restore("unused_signal")
