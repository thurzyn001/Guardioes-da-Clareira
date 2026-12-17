class_name WorldLayout
extends RefCounted
## Single source of truth for spatial world bounds, northern ward wall / gate corridor,
## meadow spawn limits, safe building placement limits, and southern coastal beach zones.

# Northern Deep Forest mossy ward wall & gate entrance
const NORTH_WALL_Y: float = -454.0
const GATE_HALF_GAP: float = 24.0
const GATE_POS := Vector2(0.0, NORTH_WALL_Y)
const GATE_FORBID_HALF_X: float = 46.0
const GATE_FORBID_MAX_Y: float = -318.0
const GATE_TRAIL_CLEAR_HALF_X: float = 42.0
const GATE_TRAIL_CLEAR_MAX_Y: float = -310.0

# Playable bounds for ground drops & clamping inside WorldBounds
const PLAYABLE_MIN_X: float = -474.0
const PLAYABLE_MAX_X: float = 474.0
const PLAYABLE_MIN_Y: float = -452.0
const PLAYABLE_MAX_Y: float = 474.0

# Safe interior bounds for placing structures (WorldChest, etc.)
const SAFE_PLACE_MIN_X: float = -444.0
const SAFE_PLACE_MAX_X: float = 444.0
const SAFE_PLACE_MIN_Y: float = -418.0
const SAFE_PLACE_MAX_Y: float = 352.0

# Meadow biome resource & letter spawn ranges (strictly north of beach sand)
const MEADOW_SPAWN_MIN_Y: float = -400.0
const MEADOW_SPAWN_MAX_Y: float = 324.0
const MEADOW_MAX_Y: float = 328.0
const LETTER_HOST_MAX_X: float = 435.0
const LETTER_HOST_MIN_Y: float = -445.0
const LETTER_HOST_MAX_Y: float = 325.0
const BACKPACK_CLAMP_X: float = 455.0
const BACKPACK_CLAMP_MIN_Y: float = -440.0
const BACKPACK_CLAMP_MAX_Y: float = 455.0

# Southern coastal beach & shoreline lines
const SAND_START_Y: float = 368.0
const SHORELINE_Y: float = 456.0
const PIER_APPROACH_CLEAR_HALF_X: float = 42.0
const PIER_APPROACH_MIN_Y: float = 295.0


static func clamp_playable(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, PLAYABLE_MIN_X, PLAYABLE_MAX_X),
		clampf(pos.y, PLAYABLE_MIN_Y, PLAYABLE_MAX_Y)
	)


static func is_in_north_gate_corridor(pos: Vector2) -> bool:
	return absf(pos.x) < GATE_FORBID_HALF_X and pos.y < GATE_FORBID_MAX_Y
