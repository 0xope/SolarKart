extends RefCounted

## Builds the mesh for AirBits.gdshader: loose squares in three depth layers.
## Build tool only.

static func build(near: int, middle: int, far: int, seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for layer in 3:
		for k in [near, middle, far][layer]:
			var a := Vector2(rng.randf(), rng.randf())
			var b := Vector2(rng.randf(), float(layer) + rng.randf_range(0.01, 0.98))
			var o := v.size()
			for c in [Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0)]:
				v.append(c)
				uv.append(a)
				uv2.append(b)
			idx.append_array(PackedInt32Array([o, o + 1, o + 2, o, o + 2, o + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
