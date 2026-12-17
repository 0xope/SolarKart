extends Node3D

## The live 3D world behind the menus. The main menu shows the real Tropical Ring start
## line; every other screen keeps the menu track it always had. Only one is ever active.

const RING_ENV := preload("res://Game/Scenes/Tropical/MenuRingEnvironment.tres")
const RING_SUN := 0.8

@onready var _ring := $MenuTropicalRing as Node3D
@onready var _track_env: Environment = $WorldEnvironment.environment
@onready var _track_sun: float = $Sun.light_energy

func show_ring(on: bool) -> void:
	_ring.visible = on
	_ring.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	$TropicalWorld.visible = not on
	$WorldEnvironment.environment = RING_ENV if on else _track_env
	$Sun.light_energy = RING_SUN if on else _track_sun
