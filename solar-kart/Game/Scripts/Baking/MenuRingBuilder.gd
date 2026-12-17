extends SceneTree

## Bakes the main menu background: the start of Tropical Ring, without any race
## systems. Run again after the Tropical Ring track or island changes (never --headless):
##   godot --path solar-kart -s res://Game/Scripts/Baking/MenuRingBuilder.gd
## Only the road near the start is kept; the island and gantry are the real ones.

const SOURCE := "res://Game/Scenes/TropicalTrack.tscn"
const OUT_ROAD := "res://Game/Scenes/Tropical/MenuStartRoad.res"
const OUT := "res://Game/Scenes/Menus/MenuTropicalRing.tscn"
const KEEP_RADIUS := 330.0

func _initialize() -> void:
	var src := (load(SOURCE) as PackedScene).instantiate()
	var track := src.get_node("Track")
	src.remove_child(track)
	root.add_child(track)
	for i in 4:
		await process_frame
	var mesh := ArrayMesh.new()
	for n in track.get_children():
		if n is CSGPolygon3D:
			_add(mesh, n.get_meshes()[1], n.transform, n.material)
	ResourceSaver.save(mesh, OUT_ROAD, ResourceSaver.FLAG_COMPRESS)

	var out := Node3D.new()
	out.name = "MenuTropicalRing"
	var road := MeshInstance3D.new()
	road.name = "Road"
	road.mesh = load(OUT_ROAD)
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own(out, road)
	var line := track.get_node("StartLine").duplicate() as MeshInstance3D
	_own(out, line)
	var gantry := (load("res://Game/Scenes/Tropical/StartGantry.scn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	gantry.name = "Gantry"
	gantry.transform = track.get_node("Gantry").transform
	gantry.set("idle", Color(1.0, 0.16, 0.12))       # red start lights on the menu
	_own(out, gantry)
	var island := (load("res://Game/Scenes/Tropical/TropicalIsland.scn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	island.name = "TropicalIsland"
	_own(out, island)
	var packed := PackedScene.new()
	packed.pack(out)
	ResourceSaver.save(packed, OUT)
	# sky + light of the race, used while the main menu is open
	ResourceSaver.save(src.get_node("WorldEnvironment").environment.duplicate(), "res://Game/Scenes/Tropical/MenuRingEnvironment.tres")
	print("baked: ", mesh.get_surface_count(), " surfaces")
	quit()

func _own(parent: Node, n: Node) -> void:
	parent.add_child(n)
	n.owner = parent

func _add(mesh: ArrayMesh, from: Mesh, xf: Transform3D, mat: Material) -> void:
	for s in from.get_surface_count():
		var a := from.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t in range(0, idx.size(), 3):
			var c := xf * ((v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0)
			if Vector2(c.x, c.z).length() > KEEP_RADIUS:
				continue
			for k in 3:
				var i := idx[t + k]
				st.set_normal(xf.basis * nr[i])
				st.set_uv(uv[i])
				st.add_vertex(xf * v[i])
		st.index()
		st.set_material(mat)
		st.commit(mesh)
