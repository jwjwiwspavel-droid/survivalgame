extends RefCounted
## Склеивает мелкие детали модели в один меш: выглядит так же, а видеокарта
## получает 1–2 вызова отрисовки вместо десятков. Это главное для слабых телефонов.
## Детали объединяются только внутри своего узла, поэтому крышки, затворы
## и руки двигаются как раньше. Прозрачные и светящиеся детали не трогаются.

static var _cache := {}
static var _mats := {}


## root — корень модели, prefix — имя модели для кэша, keep — детали, к которым
## обращается код, range_end — дальше этого расстояния модель не рисуется (0 — всегда).
static func merge(root: Node3D, prefix: String, keep: Array = [], range_end: float = 0.0) -> void:
	var pivots: Array = [root]
	var i := 0
	while i < pivots.size():
		for c in pivots[i].get_children():
			if c is Node3D and not c is MeshInstance3D:
				pivots.append(c)
		i += 1
	for pivot in pivots:
		_merge_node(pivot, prefix, keep)
		if range_end > 0.0:
			for c in pivot.get_children():
				if c is MeshInstance3D:
					c.visibility_range_end = range_end
					c.visibility_range_end_margin = 4.0


static func _merge_node(pivot: Node3D, prefix: String, keep: Array) -> void:
	# отбрасывать тень или нет — свойство всего объекта, поэтому склеиваем раздельно
	var by_shadow := {}
	for c in pivot.get_children():
		var mi := c as MeshInstance3D
		if mi == null or keep.has(mi) or not _can_merge(mi):
			continue
		if not by_shadow.has(mi.cast_shadow):
			by_shadow[mi.cast_shadow] = []
		by_shadow[mi.cast_shadow].append(mi)
	for shadow in by_shadow:
		var parts: Array = by_shadow[shadow]
		if parts.size() < 2:
			continue
		var merged := MeshInstance3D.new()
		merged.mesh = _combined(parts, prefix)
		merged.cast_shadow = shadow
		pivot.add_child(merged)
		for mi in parts:
			pivot.remove_child(mi)
			mi.free()


static func _can_merge(mi: MeshInstance3D) -> bool:
	var m := mi.material_override as StandardMaterial3D
	return m != null and mi.mesh != null and mi.visible and mi.get_child_count() == 0 \
		and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
		and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
		and m.cull_mode == BaseMaterial3D.CULL_BACK \
		and m.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
		and not m.emission_enabled and m.albedo_texture == null


## Один меш из нескольких деталей: цвет уходит в вершины, металл и остальное —
## две поверхности, чтобы блеск остался как был.
static func _combined(parts: Array, prefix: String) -> ArrayMesh:
	var signature := []
	for mi in parts:
		var m: StandardMaterial3D = mi.material_override
		signature.append([mi.mesh.get_class(), mi.mesh.get_aabb(), mi.transform, m.albedo_color, m.metallic, m.roughness])
	var key := "%s|%d|%d" % [prefix, parts.size(), signature.hash()]
	if _cache.has(key):
		return _cache[key]

	var mesh := ArrayMesh.new()
	for metal in [false, true]:
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		var metal_sum := 0.0
		var rough_sum := 0.0
		for mi in parts:
			var m: StandardMaterial3D = mi.material_override
			if (m.metallic >= 0.5) != metal:
				continue
			var xf: Transform3D = mi.transform
			var normal_basis: Basis = xf.basis.inverse().transposed()
			for s in mi.mesh.get_surface_count():
				var a: Array = mi.mesh.get_mesh_arrays() if mi.mesh is PrimitiveMesh else mi.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var start := verts.size()
				for k in v.size():
					verts.append(xf * v[k])
					norms.append((normal_basis * n[k]).normalized())
					cols.append(m.albedo_color)
				if indices.is_empty():
					for k in v.size():
						idx.append(start + k)
				else:
					for k in indices:
						idx.append(start + k)
				metal_sum += m.metallic * v.size()
				rough_sum += m.roughness * v.size()
		if verts.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1,
			_material(metal_sum / verts.size(), rough_sum / verts.size()))
	_cache[key] = mesh
	return mesh


static func _material(metal: float, rough: float) -> StandardMaterial3D:
	var key := "%.1f|%.1f" % [metal, rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.metallic = metal
		m.roughness = rough
		_mats[key] = m
	return _mats[key]
