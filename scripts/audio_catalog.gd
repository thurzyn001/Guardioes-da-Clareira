class_name AudioCatalog
extends RefCounted
## Central catalog of audio buses, channel defaults, SFX definitions/groups, and normalized music tracks.

const AMBIENT_WIND_PATH := "res://assets/audio/ambient/wind_grass.wav"

const CHANNEL_ORDER := ["music", "sfx", "birds", "wind", "grass", "leaves"]

const CHANNELS := {
	"music": {"bus": "Music", "send": "Master", "label": "Musica", "default_vol": 0.55},
	"sfx": {"bus": "SFX", "send": "Master", "label": "Efeitos (geral)", "default_vol": 0.80},
	"birds": {"bus": "Birds", "send": "SFX", "label": "Passaros", "default_vol": 0.75},
	"wind": {"bus": "Wind", "send": "SFX", "label": "Vento", "default_vol": 0.70},
	"grass": {"bus": "Grass", "send": "SFX", "label": "Grama", "default_vol": 0.75},
	"leaves": {"bus": "Leaves", "send": "SFX", "label": "Folhas", "default_vol": 0.75},
}

const SFX_DEFS := {
	"step": {"path": "res://assets/audio/sfx/step.wav", "bus": "SFX"},
	"step_1": {"path": "res://assets/audio/sfx/step_1.wav", "bus": "SFX"},
	"step_2": {"path": "res://assets/audio/sfx/step_2.wav", "bus": "SFX"},
	"step_3": {"path": "res://assets/audio/sfx/step_3.wav", "bus": "SFX"},
	"axe_wood": {"path": "res://assets/audio/sfx/axe_wood.wav", "bus": "SFX"},
	"axe_wood_1": {"path": "res://assets/audio/sfx/axe_wood_1.wav", "bus": "SFX"},
	"axe_wood_2": {"path": "res://assets/audio/sfx/axe_wood_2.wav", "bus": "SFX"},
	"axe_wood_3": {"path": "res://assets/audio/sfx/axe_wood_3.wav", "bus": "SFX"},
	"tree_break": {"path": "res://assets/audio/sfx/tree_break.wav", "bus": "SFX"},
	"pick_stone": {"path": "res://assets/audio/sfx/pick_stone.wav", "bus": "SFX"},
	"pick_stone_1": {"path": "res://assets/audio/sfx/pick_stone_1.wav", "bus": "SFX"},
	"pick_stone_2": {"path": "res://assets/audio/sfx/pick_stone_2.wav", "bus": "SFX"},
	"pick_stone_3": {"path": "res://assets/audio/sfx/pick_stone_3.wav", "bus": "SFX"},
	"rock_break": {"path": "res://assets/audio/sfx/rock_break.wav", "bus": "SFX"},
	"clink_immune": {"path": "res://assets/audio/sfx/clink_immune.wav", "bus": "SFX"},
	"pickup": {"path": "res://assets/audio/sfx/pickup.wav", "bus": "SFX"},
	"inv_move": {"path": "res://assets/audio/sfx/inv_move.wav", "bus": "SFX"},
	"inv_open": {"path": "res://assets/audio/sfx/inv_open.wav", "bus": "SFX"},
	"jump": {"path": "res://assets/audio/sfx/jump.wav", "bus": "SFX"},
	"land": {"path": "res://assets/audio/sfx/land.wav", "bus": "SFX"},
	"bonk": {"path": "res://assets/audio/sfx/bonk.wav", "bus": "SFX"},
	"bubble_pop": {"path": "res://assets/audio/sfx/bubble_pop.wav", "bus": "SFX"},
	"dust_off": {"path": "res://assets/audio/sfx/dust_off.wav", "bus": "SFX"},
	"speech_blip": {"path": "res://assets/audio/sfx/speech_blip.wav", "bus": "SFX"},
	"lantern_buzz": {"path": "res://assets/audio/ambient/lantern_buzz.wav", "bus": "SFX"},
	"bird_1": {"path": "res://assets/audio/ambient/bird_1.wav", "bus": "Birds"},
	"bird_2": {"path": "res://assets/audio/ambient/bird_2.wav", "bus": "Birds"},
	"bird_3": {"path": "res://assets/audio/ambient/bird_3.wav", "bus": "Birds"},
	"bird_4": {"path": "res://assets/audio/ambient/bird_4.wav", "bus": "Birds"},
	"bird_5": {"path": "res://assets/audio/ambient/bird_5.wav", "bus": "Birds"},
	"bird_6": {"path": "res://assets/audio/ambient/bird_6.wav", "bus": "Birds"},
	"wind_gust": {"path": "res://assets/audio/ambient/wind_gust.wav", "bus": "Wind"},
	"wind_gust_1": {"path": "res://assets/audio/ambient/wind_gust_1.wav", "bus": "Wind"},
	"wind_gust_2": {"path": "res://assets/audio/ambient/wind_gust_2.wav", "bus": "Wind"},
	"grass_swish": {"path": "res://assets/audio/ambient/grass_swish.wav", "bus": "Grass"},
	"grass_swish_1": {"path": "res://assets/audio/ambient/grass_swish_1.wav", "bus": "Grass"},
	"grass_swish_2": {"path": "res://assets/audio/ambient/grass_swish_2.wav", "bus": "Grass"},
	"grass_swish_3": {"path": "res://assets/audio/ambient/grass_swish_3.wav", "bus": "Grass"},
	"leaf_rustle": {"path": "res://assets/audio/ambient/leaf_rustle.wav", "bus": "Leaves"},
	"leaf_rustle_1": {"path": "res://assets/audio/ambient/leaf_rustle_1.wav", "bus": "Leaves"},
	"leaf_rustle_2": {"path": "res://assets/audio/ambient/leaf_rustle_2.wav", "bus": "Leaves"},
	"leaf_rustle_3": {"path": "res://assets/audio/ambient/leaf_rustle_3.wav", "bus": "Leaves"},
}

const SFX_GROUPS := {
	"step": ["step", "step_1", "step_2", "step_3"],
	"axe_wood": ["axe_wood", "axe_wood_1", "axe_wood_2", "axe_wood_3"],
	"pick_stone": ["pick_stone", "pick_stone_1", "pick_stone_2", "pick_stone_3"],
	"bird": ["bird_1", "bird_2", "bird_3", "bird_4", "bird_5", "bird_6"],
	"wind_gust": ["wind_gust", "wind_gust_1", "wind_gust_2"],
	"grass_swish": ["grass_swish", "grass_swish_1", "grass_swish_2", "grass_swish_3"],
	"leaf_rustle": ["leaf_rustle", "leaf_rustle_1", "leaf_rustle_2", "leaf_rustle_3"],
}

const TRACK_INFOS := [
	{"title": "1. Morning Meadow", "path": "res://assets/audio/music/track_01.wav", "gain_db": 0.0},
	{"title": "2. Sunny Clover", "path": "res://assets/audio/music/track_02.wav", "gain_db": 2.8},
	{"title": "3. Breeze & Blossoms", "path": "res://assets/audio/music/track_03.wav", "gain_db": 2.2},
	{"title": "4. Cozy Woods", "path": "res://assets/audio/music/track_04.wav", "gain_db": 0.6},
	{"title": "5. Golden Afternoon", "path": "res://assets/audio/music/track_05.wav", "gain_db": 0.0},
	{"title": "6. Gentle Brook", "path": "res://assets/audio/music/track_06.wav", "gain_db": 1.9},
	{"title": "7. Blossom Dance", "path": "res://assets/audio/music/track_07.wav", "gain_db": 0.0},
	{"title": "8. Starry Campfire", "path": "res://assets/audio/music/track_08.wav", "gain_db": 2.6},
	{"title": "9. Pebble Path", "path": "res://assets/audio/music/track_09.wav", "gain_db": 0.6},
	{"title": "10. Pastel Sunset", "path": "res://assets/audio/music/track_10.wav", "gain_db": 1.2},
]
