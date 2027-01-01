class_name VoxelSketchLayer
extends RefCounted
## Persistent sketch layer: editable vertices/segments (pencil strokes) and planar faces
## detected whenever a newly added segment closes a coplanar simple loop.
## Stored as plain dictionaries in shape/collision/part data; not part of the solid mesh.

const EPS := 1.0e-3
const COPLANAR_EPS := 3.0e-3
const MIN_LENGTH := 0.005
const MAX_FACE_VERTS := 64

var vertices: Array = []
var strokes: Array = []
var faces: Array = []
var use_bounds := false
var bounds_min := Vector3.ZERO
var bounds_max := Vector3.ONE
var _next_stroke_id := 1
var _next_face_id := 1


func clear() -> void:
	vertices.clear()
	strokes.clear()
	faces.clear()
	_next_stroke_id = 1
	_next_face_id = 1


func is_empty() -> bool:
	return strokes.is_empty() and faces.is_empty()


func stroke_count() -> int:
	return strokes.size()


func face_count() -> int:
	return faces.size()


func _in_bounds(point: Vector3) -> bool:
	if not use_bounds:
		return true
	const B_EPS := 1.0e-4
	return point.x >= bounds_min.x - B_EPS and point.x <= bounds_max.x + B_EPS and point.y >= bounds_min.y - B_EPS and point.y <= bounds_max.y + B_EPS and point.z >= bounds_min.z - B_EPS and point.z <= bounds_max.z + B_EPS


func _find_vertex(point: Vector3) -> int:
	for i in vertices.size():
		if (vertices[i]["pos"] as Vector3).distance_to(point) <= EPS:
			return i
	return -1


func _vertex_pos(index: int) -> Vector3:
	if index < 0 or index >= vertices.size():
		return Vector3.ZERO
	return vertices[index]["pos"]


func _face_positions(face: Dictionary) -> PackedVector3Array:
	var result := PackedVector3Array()
	var indices: PackedInt32Array = face.get("vertices", PackedInt32Array())
	for vi in indices:
		if vi >= 0 and vi < vertices.size():
			result.append(vertices[vi]["pos"])
	return result


func _newell_normal(positions: Array) -> Vector3:
	var normal := Vector3.ZERO
	var count := positions.size()
	if count < 3:
		return normal
	for i in count:
		var a: Vector3 = positions[i]
		var b: Vector3 = positions[(i + 1) % count]
		normal.x += (a.y - b.y) * (a.z + b.z)
		normal.y += (a.z - b.z) * (a.x + b.x)
		normal.z += (a.x - b.x) * (a.y + b.y)
	return normal


func _basis_for_normal(normal: Vector3) -> Array:
	var n := normal.normalized()
	var u := Vector3.RIGHT - n * n.x
	if u.length_squared() < 1.0e-5:
		u = Vector3.UP - n * n.y
	if u.length_squared() < 1.0e-5:
		u = Vector3.FORWARD - n * n.dot(Vector3.FORWARD)
	u = u.normalized()
	var v := n.cross(u)
	if v.length_squared() < 1.0e-5:
		v = Vector3.FORWARD - u * u.dot(Vector3.FORWARD)
	v = (v - u * u.dot(v)).normalized()
	return [u, v]


func angle_basis(normal: Vector3) -> Array:
	var n := normal.normalized()
	var x_proj := Vector3.RIGHT - n * n.x
	var u: Vector3
	var ref_name := "+X"
	if x_proj.length_squared() > 1.0e-4:
		u = x_proj.normalized()
	else:
		ref_name = "+Y"
		var y_proj := Vector3.UP - n * n.y
		if y_proj.length_squared() < 1.0e-4:
			y_proj = Vector3.FORWARD - n * Vector3.FORWARD.dot(n)
		u = y_proj.normalized()
	var z_proj := Vector3.BACK - n * n.z
	var v: Vector3
	if z_proj.length_squared() > 1.0e-4 and absf(z_proj.normalized().dot(u)) < 0.999:
		v = z_proj.normalized()
	else:
		var y_proj2 := Vector3.UP - n * n.y
		if y_proj2.length_squared() > 1.0e-4 and absf(y_proj2.normalized().dot(u)) < 0.999:
			v = y_proj2.normalized()
		else:
			v = n.cross(u).normalized()
	v = v - u * u.dot(v)
	if v.length_squared() < 1.0e-6:
		v = n.cross(u)
	v = v.normalized()
	return [ref_name, u, v]


func _axis_label(direction: Vector3) -> String:
	var ax := absf(direction.x)
	var ay := absf(direction.y)
	var az := absf(direction.z)
	if ax >= ay and ax >= az:
		return ("-X" if direction.x < 0.0 else "+X")
	if ay >= ax and ay >= az:
		return ("-Y" if direction.y < 0.0 else "+Y")
	return ("-Z" if direction.z < 0.0 else "+Z")


func angle_reference_text(normal: Vector3) -> String:
	var basis := angle_basis(normal)
	var u: Vector3 = basis[1]
	var v: Vector3 = basis[2]
	return "Réf. %s → %s" % [_axis_label(u), _axis_label(v)]


func _project_to_plane(point: Vector3, plane_origin: Vector3, plane_normal: Vector3) -> Vector3:
	var n := plane_normal.normalized()
	return point - n * (point - plane_origin).dot(n)


func _segments_intersect_2d(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var d1 := (b - a)
	var d2 := (d - c)
	var denom := d1.x * d2.y - d1.y * d2.x
	if absf(denom) < 1.0e-9:
		return false
	var t := ((c.x - a.x) * d2.y - (c.y - a.y) * d2.x) / denom
	var u := ((c.x - a.x) * d1.y - (c.y - a.y) * d1.x) / denom
	return t > 1.0e-5 and t < 1.0 - 1.0e-5 and u > 1.0e-5 and u < 1.0 - 1.0e-5


func _simple_2d(points: Array) -> bool:
	var count := points.size()
	if count < 3:
		return false
	for i in count:
		var a: Vector2 = points[i]
		var b: Vector2 = points[(i + 1) % count]
		for j in range(i + 2, count):
			if i == 0 and j == count - 1:
				continue
			var c: Vector2 = points[j]
			var d: Vector2 = points[(j + 1) % count]
			if _segments_intersect_2d(a, b, c, d):
				return false
	return true


func _positions_planar(positions: Array, normal: Vector3) -> bool:
	if positions.size() < 3:
		return false
	var n := normal.normalized()
	var origin: Vector3 = positions[0]
	for p_variant in positions:
		var p: Vector3 = p_variant
		if absf((p - origin).dot(n)) > COPLANAR_EPS:
			return false
	return true


func _plane_key(stroke: Dictionary) -> String:
	var n: Vector3 = (stroke.get("plane_normal", Vector3.UP) as Vector3).normalized()
	var origin: Vector3 = stroke.get("plane_origin", Vector3.ZERO)
	var d := n.dot(origin)
	return "%d_%d_%d_%d" % [roundi(n.x * 1000.0), roundi(n.y * 1000.0), roundi(n.z * 1000.0), roundi(d * 1000.0)]


func _edge_between(a: int, b: int) -> int:
	for i in strokes.size():
		var st: Dictionary = strokes[i]
		var sa := int(st["a"])
		var sb := int(st["b"])
		if (sa == a and sb == b) or (sa == b and sb == a):
			return i
	return -1


func _next_half_edge_vertex(to_v: int, from_v: int, neighbors: Dictionary, coords: Dictionary) -> int:
	var list: Array = neighbors.get(to_v, [])
	if list.size() <= 1:
		return -1
	var to_pos: Vector2 = coords[to_v]
	var from_pos: Vector2 = coords[from_v]
	var back_vec := from_pos - to_pos
	var back_angle := atan2(back_vec.y, back_vec.x)
	var best := -1
	var best_delta := 1.0e9
	for neighbor_variant in list:
		var other := int(neighbor_variant)
		if other == from_v:
			continue
		var other_pos: Vector2 = coords[other]
		var vec := other_pos - to_pos
		var angle := atan2(vec.y, vec.x)
		var delta := back_angle - angle
		while delta <= 1.0e-9:
			delta += TAU
		while delta > TAU + 1.0e-9:
			delta -= TAU
		if delta < best_delta:
			best_delta = delta
			best = other
	return best


func _rebuild_faces_from_strokes() -> void:
	var groups := {}
	for i in strokes.size():
		var st: Dictionary = strokes[i]
		if int(st["a"]) == int(st["b"]):
			continue
		var key := _plane_key(st)
		if not groups.has(key):
			groups[key] = {"normal": (st.get("plane_normal", Vector3.UP) as Vector3).normalized(), "strokes": []}
		(groups[key]["strokes"] as Array).append(i)
	var new_faces: Array = []
	for key_variant in groups.keys():
		var group: Dictionary = groups[key_variant]
		var normal: Vector3 = group["normal"]
		var group_strokes: Array = group["strokes"]
		if group_strokes.is_empty():
			continue
		var basis := _basis_for_normal(normal)
		var u: Vector3 = basis[0]
		var v: Vector3 = basis[1]
		var coords := {}
		var neighbors := {}
		for si_variant in group_strokes:
			var st: Dictionary = strokes[int(si_variant)]
			var a := int(st["a"])
			var b := int(st["b"])
			for vi in [a, b]:
				if not coords.has(vi):
					var p := _vertex_pos(vi)
					coords[vi] = Vector2(p.dot(u), p.dot(v))
				if not neighbors.has(vi):
					neighbors[vi] = []
			if not (neighbors[a] as Array).has(b):
				(neighbors[a] as Array).append(b)
			if not (neighbors[b] as Array).has(a):
				(neighbors[b] as Array).append(a)
		var visited := {}
		for si_variant in group_strokes:
			var st: Dictionary = strokes[int(si_variant)]
			var a := int(st["a"])
			var b := int(st["b"])
			for direction in 2:
				var start_from := a if direction == 0 else b
				var start_to := b if direction == 0 else a
				var start_key := "%d>%d" % [start_from, start_to]
				if visited.has(start_key):
					continue
				var cycle_vertices: Array = [start_from]
				var cycle_edges: Array = []
				var cur_from := start_from
				var cur_to := start_to
				var closed := false
				for _step in 256:
					var key_dir := "%d>%d" % [cur_from, cur_to]
					if visited.has(key_dir):
						break
					visited[key_dir] = true
					var ei := _edge_between(cur_from, cur_to)
					if ei < 0:
						break
					cycle_edges.append(int((strokes[ei] as Dictionary)["id"]))
					cycle_vertices.append(cur_to)
					var next_v := _next_half_edge_vertex(cur_to, cur_from, neighbors, coords)
					if next_v < 0:
						break
					cur_from = cur_to
					cur_to = next_v
					if cur_from == start_from and cur_to == start_to:
						cycle_vertices.pop_back()
						closed = true
						break
				if not closed or cycle_vertices.size() < 3 or cycle_vertices.size() > MAX_FACE_VERTS:
					continue
				var positions: Array = []
				for vi in cycle_vertices:
					positions.append(_vertex_pos(int(vi)))
				if not _positions_planar(positions, normal):
					continue
				var flat: Array = []
				for p_variant in positions:
					var p: Vector3 = p_variant
					flat.append(Vector2(p.dot(u), p.dot(v)))
				if not _simple_2d(flat):
					continue
				var signed_area := 0.0
				for i in flat.size():
					var pa: Vector2 = flat[i]
					var pb: Vector2 = flat[(i + 1) % flat.size()]
					signed_area += pa.x * pb.y - pb.x * pa.y
				if signed_area * 0.5 <= 1.0e-4:
					continue
				var slot := str((strokes[int(group_strokes[0])] as Dictionary).get("slot", "top"))
				var face := {
					"id": _next_face_id,
					"vertices": PackedInt32Array(cycle_vertices),
					"strokes": PackedInt32Array(cycle_edges),
					"plane_normal": normal,
					"slot": slot,
				}
				_next_face_id += 1
				new_faces.append(face)
	faces = new_faces


func _find_edge_at_point(point: Vector3) -> Dictionary:
	var best := {}
	var best_dist := 2.0e-3
	for i in strokes.size():
		var st: Dictionary = strokes[i]
		var a := _vertex_pos(int(st["a"]))
		var b := _vertex_pos(int(st["b"]))
		var ab := b - a
		var len_sq := ab.length_squared()
		if len_sq < 1.0e-10:
			continue
		var t := clampf((point - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest := a + ab * t
		var dist := point.distance_to(closest)
		if dist < best_dist and t > 1.0e-3 and t < 1.0 - 1.0e-3:
			best_dist = dist
			best = {"stroke": i, "point": closest}
	return best


func _vertex_at_or_split(point: Vector3) -> int:
	var existing := _find_vertex(point)
	if existing >= 0:
		return existing
	var hit := _find_edge_at_point(point)
	if not hit.is_empty():
		var si := int(hit["stroke"])
		var split_point: Vector3 = hit["point"]
		var st: Dictionary = strokes[si]
		var a := int(st["a"])
		var b := int(st["b"])
		var mid := vertices.size()
		vertices.append({"pos": split_point, "locked": false})
		var second_id := _next_stroke_id
		_next_stroke_id += 1
		st["b"] = mid
		strokes.append({
			"id": second_id,
			"a": mid,
			"b": b,
			"plane_origin": st.get("plane_origin", Vector3.ZERO),
			"plane_normal": st.get("plane_normal", Vector3.UP),
			"slot": str(st.get("slot", "top")),
		})
		return mid
	vertices.append({"pos": point, "locked": false})
	return vertices.size() - 1


func add_stroke(a: Vector3, b: Vector3, plane_origin: Vector3, plane_normal: Vector3, slot: String) -> Dictionary:
	var normal := plane_normal.normalized()
	if normal.length_squared() < 1.0e-8:
		return {"ok": false, "error": "Plan de trait invalide."}
	var pa := _project_to_plane(a, plane_origin, normal)
	var pb := _project_to_plane(b, plane_origin, normal)
	if not _in_bounds(pa) or not _in_bounds(pb):
		return {"ok": false, "error": "Trait hors des limites."}
	if pa.distance_to(pb) < MIN_LENGTH:
		return {"ok": false, "error": "Trait trop court."}
	var backup_vertices := vertices.duplicate(true)
	var backup_strokes := strokes.duplicate(true)
	var backup_faces := faces.duplicate(true)
	var backup_next_stroke := _next_stroke_id
	var backup_next_face := _next_face_id
	var va := _vertex_at_or_split(pa)
	var vb := _vertex_at_or_split(pb)
	if va == vb:
		_restore_state(backup_vertices, backup_strokes, backup_faces, backup_next_stroke, backup_next_face)
		return {"ok": false, "error": "Trait trop court."}
	for stroke_variant in strokes:
		var st: Dictionary = stroke_variant
		if (int(st["a"]) == va and int(st["b"]) == vb) or (int(st["a"]) == vb and int(st["b"]) == va):
			_restore_state(backup_vertices, backup_strokes, backup_faces, backup_next_stroke, backup_next_face)
			return {"ok": false, "error": "Ce trait existe déjà."}
	var new_id := _next_stroke_id
	_next_stroke_id += 1
	strokes.append({
		"id": new_id,
		"a": va,
		"b": vb,
		"plane_origin": plane_origin,
		"plane_normal": normal,
		"slot": slot,
	})
	var stroke_index := strokes.size() - 1
	var before_faces := faces.size()
	_rebuild_faces_from_strokes()
	var created_count := maxi(0, faces.size() - before_faces)
	return {
		"ok": true,
		"stroke_index": stroke_index,
		"stroke_id": new_id,
		"created_faces": created_count,
	}


func _restore_state(backup_vertices: Array, backup_strokes: Array, backup_faces: Array, backup_next_stroke: int, backup_next_face: int) -> void:
	vertices = backup_vertices
	strokes = backup_strokes
	faces = backup_faces
	_next_stroke_id = backup_next_stroke
	_next_face_id = backup_next_face


func set_stroke_lock(stroke_index: int, endpoint: int, locked: bool) -> void:
	if stroke_index < 0 or stroke_index >= strokes.size():
		return
	var stroke: Dictionary = strokes[stroke_index]
	var vi := int(stroke["a"]) if endpoint == 0 else int(stroke["b"])
	if vi >= 0 and vi < vertices.size():
		vertices[vi]["locked"] = locked


func is_stroke_point_locked(stroke_index: int, endpoint: int) -> bool:
	if stroke_index < 0 or stroke_index >= strokes.size():
		return false
	var stroke: Dictionary = strokes[stroke_index]
	var vi := int(stroke["a"]) if endpoint == 0 else int(stroke["b"])
	if vi < 0 or vi >= vertices.size():
		return false
	return bool(vertices[vi].get("locked", false))


func get_stroke_view() -> Array:
	var result: Array = []
	for i in strokes.size():
		var st: Dictionary = strokes[i]
		var a := _vertex_pos(int(st["a"]))
		var b := _vertex_pos(int(st["b"]))
		result.append({
			"id": int(st["id"]),
			"a": a,
			"b": b,
			"lock_a": bool(vertices[int(st["a"])].get("locked", false)),
			"lock_b": bool(vertices[int(st["b"])].get("locked", false)),
			"plane_origin": st.get("plane_origin", Vector3.ZERO),
			"plane_normal": st.get("plane_normal", Vector3.UP),
			"slot": str(st.get("slot", "top")),
		})
	return result


func get_stroke_info(stroke_index: int) -> Dictionary:
	if stroke_index < 0 or stroke_index >= strokes.size():
		return {}
	var view_variant = get_stroke_view()[stroke_index]
	var view: Dictionary = view_variant
	var a: Vector3 = view["a"]
	var b: Vector3 = view["b"]
	var direction := b - a
	var length := direction.length()
	var normal: Vector3 = (view["plane_normal"] as Vector3).normalized()
	var basis := angle_basis(normal)
	var u: Vector3 = basis[1]
	var v: Vector3 = basis[2]
	var angle_deg := 0.0
	if length > 1.0e-6:
		var d := direction / length
		angle_deg = rad_to_deg(atan2(d.dot(v), d.dot(u)))
		if angle_deg <= -180.0:
			angle_deg += 360.0
		elif angle_deg > 180.0:
			angle_deg -= 360.0
	return {
		"a": a,
		"b": b,
		"lock_a": bool(view["lock_a"]),
		"lock_b": bool(view["lock_b"]),
		"length": length,
		"angle_deg": angle_deg,
		"plane_origin": view["plane_origin"],
		"plane_normal": normal,
		"slot": view["slot"],
		"angle_reference": angle_reference_text(normal),
	}


func _move_vertex_checked(vi: int, target: Vector3) -> String:
	if vi < 0 or vi >= vertices.size():
		return "Sommet introuvable."
	if bool(vertices[vi].get("locked", false)):
		return "Point verrouillé."
	if not _in_bounds(target):
		return "Point hors des limites."
	var stroke_plane_origin := Vector3.ZERO
	var stroke_plane_normal := Vector3.UP
	for stroke_variant in strokes:
		var st: Dictionary = stroke_variant
		if int(st["a"]) == vi or int(st["b"]) == vi:
			stroke_plane_origin = st.get("plane_origin", Vector3.ZERO)
			stroke_plane_normal = st.get("plane_normal", Vector3.UP)
			break
	target = _project_to_plane(target, stroke_plane_origin, stroke_plane_normal)
	if not _in_bounds(target):
		return "Point hors des limites."
	vertices[vi]["pos"] = target
	_rebuild_faces_from_strokes()
	return ""


func set_stroke_point(stroke_index: int, endpoint: int, position: Vector3) -> String:
	if stroke_index < 0 or stroke_index >= strokes.size():
		return "Trait introuvable."
	var stroke: Dictionary = strokes[stroke_index]
	var vi := int(stroke["a"]) if endpoint == 0 else int(stroke["b"])
	if bool(vertices[vi].get("locked", false)):
		return "Point verrouillé."
	var other_vi := int(stroke["b"]) if endpoint == 0 else int(stroke["a"])
	var target := _project_to_plane(position, stroke.get("plane_origin", Vector3.ZERO), stroke.get("plane_normal", Vector3.UP))
	if target.distance_to(_vertex_pos(other_vi)) < MIN_LENGTH:
		return "Trait trop court."
	return _move_vertex_checked(vi, target)


func set_stroke_length(stroke_index: int, new_length: float) -> String:
	if stroke_index < 0 or stroke_index >= strokes.size():
		return "Trait introuvable."
	if new_length < MIN_LENGTH:
		return "Longueur trop faible."
	var stroke: Dictionary = strokes[stroke_index]
	var ia := int(stroke["a"])
	var ib := int(stroke["b"])
	var la := bool(vertices[ia].get("locked", false))
	var lb := bool(vertices[ib].get("locked", false))
	if la and lb:
		return "Les deux points sont verrouillés."
	var pa := _vertex_pos(ia)
	var pb := _vertex_pos(ib)
	var direction := pb - pa
	if direction.length() < MIN_LENGTH:
		return "Trait dégénéré."
	direction = direction.normalized()
	if la:
		return _move_vertex_checked(ib, pa + direction * new_length)
	if lb:
		return _move_vertex_checked(ia, pb - direction * new_length)
	return _move_vertex_checked(ib, pa + direction * new_length)


func set_stroke_angle(stroke_index: int, angle_deg: float) -> String:
	if stroke_index < 0 or stroke_index >= strokes.size():
		return "Trait introuvable."
	var stroke: Dictionary = strokes[stroke_index]
	var ia := int(stroke["a"])
	var ib := int(stroke["b"])
	var la := bool(vertices[ia].get("locked", false))
	var lb := bool(vertices[ib].get("locked", false))
	if la and lb:
		return "Les deux points sont verrouillés."
	var pa := _vertex_pos(ia)
	var pb := _vertex_pos(ib)
	var length := pa.distance_to(pb)
	if length < MIN_LENGTH:
		return "Trait dégénéré."
	var normal: Vector3 = (stroke.get("plane_normal", Vector3.UP) as Vector3).normalized()
	var basis := angle_basis(normal)
	var u: Vector3 = basis[1]
	var v: Vector3 = basis[2]
	var angle_rad := deg_to_rad(angle_deg)
	var direction := (u * cos(angle_rad) + v * sin(angle_rad)).normalized()
	if la:
		return _move_vertex_checked(ib, pa + direction * length)
	if lb:
		return _move_vertex_checked(ia, pb - direction * length)
	return _move_vertex_checked(ib, pa + direction * length)


func delete_stroke(stroke_index: int) -> bool:
	if stroke_index < 0 or stroke_index >= strokes.size():
		return false
	var stroke: Dictionary = strokes[stroke_index]
	var stroke_id := int(stroke["id"])
	strokes.remove_at(stroke_index)
	_compact_vertices()
	_rebuild_faces_from_strokes()
	return true


func _compact_vertices() -> void:
	var used := {}
	for stroke_variant in strokes:
		var st: Dictionary = stroke_variant
		used[int(st["a"])] = true
		used[int(st["b"])] = true
	var mapping := {}
	var new_vertices: Array = []
	for i in vertices.size():
		if used.has(i):
			mapping[i] = new_vertices.size()
			new_vertices.append(vertices[i])
	for stroke_variant in strokes:
		var st: Dictionary = stroke_variant
		st["a"] = int(mapping.get(int(st["a"]), 0))
		st["b"] = int(mapping.get(int(st["b"]), 0))
	var kept_faces: Array = []
	for face_variant in faces:
		var face: Dictionary = face_variant
		var old_v: PackedInt32Array = face.get("vertices", PackedInt32Array())
		var new_v := PackedInt32Array()
		var valid := true
		for vi in old_v:
			if not mapping.has(vi):
				valid = false
				break
			new_v.append(int(mapping[vi]))
		if valid:
			face["vertices"] = new_v
			kept_faces.append(face)
	vertices = new_vertices
	faces = kept_faces


func get_faces() -> Array:
	var result: Array = []
	for i in faces.size():
		var face: Dictionary = faces[i]
		var positions := _face_positions(face)
		if positions.size() < 3:
			continue
		var array_positions: Array = []
		for p in positions:
			array_positions.append(p)
		var normal: Vector3 = face.get("plane_normal", Vector3.UP).normalized()
		var computed := _newell_normal(array_positions)
		var out_positions := PackedVector3Array()
		if computed.length() > 1.0e-6 and computed.normalized().dot(normal) < 0.0:
			for k in range(positions.size() - 1, -1, -1):
				out_positions.append(positions[k])
		else:
			out_positions = positions
		var centroid := Vector3.ZERO
		for p in out_positions:
			centroid += p
		centroid /= float(out_positions.size())
		result.append({
			"positions": out_positions,
			"normal": normal,
			"centroid": centroid,
			"slot": str(face.get("slot", "top")),
			"sketch": true,
			"sketch_face_index": i,
		})
	return result


func consume_face_for_profile(profile: PackedVector3Array, normal: Vector3) -> bool:
	if profile.size() < 3:
		return false
	var n := normal.normalized()
	for fi in faces.size():
		var face: Dictionary = faces[fi]
		var positions := _face_positions(face)
		if positions.size() != profile.size():
			continue
		var fn: Vector3 = face.get("plane_normal", Vector3.UP).normalized()
		if absf(fn.dot(n)) < 0.99:
			continue
		var used: Array = []
		used.resize(profile.size())
		used.fill(false)
		var matched := true
		for p in positions:
			var found := false
			for k in profile.size():
				if used[k]:
					continue
				if p.distance_to(profile[k]) <= 2.0e-3:
					used[k] = true
					found = true
					break
			if not found:
				matched = false
				break
		if not matched:
			continue
		var face_strokes: PackedInt32Array = face.get("strokes", PackedInt32Array())
		faces.remove_at(fi)
		var still_used := {}
		for other_variant in faces:
			var other: Dictionary = other_variant
			for sid in other.get("strokes", PackedInt32Array()):
				still_used[int(sid)] = true
		var kept_strokes: Array = []
		for stroke_variant in strokes:
			var st: Dictionary = stroke_variant
			var sid := int(st["id"])
			if face_strokes.has(sid) and not still_used.has(sid):
				continue
			kept_strokes.append(st)
		strokes = kept_strokes
		_compact_vertices()
		_rebuild_faces_from_strokes()
		return true
	return false


func collapse_profile_to_strokes(profile: PackedVector3Array, normal: Vector3, depth: float, slot: String) -> void:
	if profile.size() < 3:
		return
	var n := normal.normalized()
	var target_plane_normal := n
	var shift := n * depth
	var target_points: Array = []
	for i in range(profile.size() - 1, -1, -1):
		target_points.append(profile[i] + shift)
	var origin: Vector3 = target_points[0]
	for i in target_points.size():
		var a: Vector3 = target_points[i]
		var b: Vector3 = target_points[(i + 1) % target_points.size()]
		add_stroke(a, b, origin, target_plane_normal, slot)


func to_dict() -> Dictionary:
	var out_vertices: Array = []
	for vertex_variant in vertices:
		var v: Dictionary = vertex_variant
		var p: Vector3 = v.get("pos", Vector3.ZERO)
		out_vertices.append({"pos": [p.x, p.y, p.z], "locked": bool(v.get("locked", false))})
	var out_strokes: Array = []
	for stroke_variant in strokes:
		var st: Dictionary = stroke_variant
		var po: Vector3 = st.get("plane_origin", Vector3.ZERO)
		var pn: Vector3 = st.get("plane_normal", Vector3.UP)
		out_strokes.append({
			"id": int(st["id"]),
			"a": int(st["a"]),
			"b": int(st["b"]),
			"plane_origin": [po.x, po.y, po.z],
			"plane_normal": [pn.x, pn.y, pn.z],
			"slot": str(st.get("slot", "top")),
		})
	var out_faces: Array = []
	for face_variant in faces:
		var face: Dictionary = face_variant
		var pn2: Vector3 = face.get("plane_normal", Vector3.UP)
		var verts: Array = []
		for vi in face.get("vertices", PackedInt32Array()):
			verts.append(int(vi))
		var sids: Array = []
		for sid in face.get("strokes", PackedInt32Array()):
			sids.append(int(sid))
		out_faces.append({
			"id": int(face["id"]),
			"vertices": verts,
			"strokes": sids,
			"plane_normal": [pn2.x, pn2.y, pn2.z],
			"slot": str(face.get("slot", "top")),
		})
	return {
		"vertices": out_vertices,
		"strokes": out_strokes,
		"faces": out_faces,
		"next_stroke_id": _next_stroke_id,
		"next_face_id": _next_face_id,
	}


static func _vec3_from(value, fallback: Vector3) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and (value as Array).size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback


func from_dict(data: Dictionary) -> void:
	clear()
	for vertex_variant in data.get("vertices", []):
		if not (vertex_variant is Dictionary):
			continue
		var v: Dictionary = vertex_variant
		vertices.append({"pos": _vec3_from(v.get("pos", null), Vector3.ZERO), "locked": bool(v.get("locked", false))})
	for stroke_variant in data.get("strokes", []):
		if not (stroke_variant is Dictionary):
			continue
		var st: Dictionary = stroke_variant
		var a := int(st.get("a", -1))
		var b := int(st.get("b", -1))
		if a < 0 or b < 0 or a >= vertices.size() or b >= vertices.size():
			continue
		strokes.append({
			"id": int(st.get("id", _next_stroke_id)),
			"a": a,
			"b": b,
			"plane_origin": _vec3_from(st.get("plane_origin", null), Vector3.ZERO),
			"plane_normal": _vec3_from(st.get("plane_normal", null), Vector3.UP).normalized(),
			"slot": str(st.get("slot", "top")),
		})
	for face_variant in data.get("faces", []):
		if not (face_variant is Dictionary):
			continue
		var face: Dictionary = face_variant
		var verts := PackedInt32Array()
		var valid := true
		for vi in face.get("vertices", []):
			var idx := int(vi)
			if idx < 0 or idx >= vertices.size():
				valid = false
				break
			verts.append(idx)
		if not valid or verts.size() < 3:
			continue
		var sids := PackedInt32Array()
		for sid in face.get("strokes", []):
			sids.append(int(sid))
		faces.append({
			"id": int(face.get("id", _next_face_id)),
			"vertices": verts,
			"strokes": sids,
			"plane_normal": _vec3_from(face.get("plane_normal", null), Vector3.UP).normalized(),
			"slot": str(face.get("slot", "top")),
		})
	_next_stroke_id = int(data.get("next_stroke_id", _compute_next_stroke_id()))
	_next_face_id = int(data.get("next_face_id", _compute_next_face_id()))
	if _next_stroke_id < 1:
		_next_stroke_id = _compute_next_stroke_id()
	if _next_face_id < 1:
		_next_face_id = _compute_next_face_id()
	_rebuild_faces_from_strokes()


func _compute_next_stroke_id() -> int:
	var max_id := 0
	for stroke_variant in strokes:
		max_id = maxi(max_id, int((stroke_variant as Dictionary).get("id", 0)))
	return max_id + 1


func _compute_next_face_id() -> int:
	var max_id := 0
	for face_variant in faces:
		max_id = maxi(max_id, int((face_variant as Dictionary).get("id", 0)))
	return max_id + 1
