extends RefCounted
## Full-resolution world-space circuit centerline, frame, distance and width data.
## Indexed so station 0 sits at Racing/StartFinish with distance 0.0.

const VERTS_PER_STATION := 24
const MIN_STATIONS := 3
const MIN_TOTAL_LENGTH := 50.0
const MAX_JOIN_GAP := 25.0
const LAYOUT_TOLERANCE := 0.1
const MIN_DIRECTION_DOT := 0.5

static var _cache := {}

var is_valid := false
var error := ""
var points := PackedVector3Array()
var forwards := PackedVector3Array()
var rights := PackedVector3Array()
var ups := PackedVector3Array()
var distances := PackedFloat32Array()
var widths := PackedFloat32Array()
var left_widths := PackedFloat32Array()
var right_widths := PackedFloat32Array()
var total_length := 0.0
var finish_position := Vector3.ZERO
var finish_forward := Vector3.FORWARD
var raw_finish_station := -1


static func from_world(world: Node3D, cache_key := "") -> RefCounted:
	if not cache_key.is_empty() and _cache.has(cache_key):
		return _cache[cache_key]
	var route := new()
	route.build(world)
	if not cache_key.is_empty() and route.is_valid:
		_cache[cache_key] = route
	return route


static func clear_cache() -> void:
	_cache.clear()


func size() -> int:
	return points.size()


func _fail(reason: String) -> bool:
	is_valid = false
	error = reason
	points.clear()
	forwards.clear()
	rights.clear()
	ups.clear()
	distances.clear()
	widths.clear()
	left_widths.clear()
	right_widths.clear()
	total_length = 0.0
	raw_finish_station = -1
	return false


func build(world: Node3D) -> bool:
	if world == null:
		return _fail("Missing circuit scene")
	var deck := world.get_node_or_null("Circuit/Deck/Collision") as CollisionShape3D
	if not deck or not deck.shape is ConcavePolygonShape3D:
		return _fail("Missing Circuit/Deck/Collision concave shape")
	var finish := world.get_node_or_null("Racing/StartFinish") as Node3D
	if not finish:
		return _fail("Missing Racing/StartFinish marker")

	var faces: PackedVector3Array = deck.shape.get_faces()
	if faces.size() < MIN_STATIONS * VERTS_PER_STATION or faces.size() % VERTS_PER_STATION != 0:
		return _fail("Unexpected deck layout (%d vertices)" % faces.size())

	var count := faces.size() / VERTS_PER_STATION
	var raw_pts := PackedVector3Array()
	var raw_left := PackedVector3Array()
	var raw_right := PackedVector3Array()
	var raw_outer_l := PackedVector3Array()
	var raw_outer_r := PackedVector3Array()
	raw_pts.resize(count)
	raw_left.resize(count)
	raw_right.resize(count)
	raw_outer_l.resize(count)
	raw_outer_r.resize(count)

	# Baked deck uses 8 triangles per station: offset 1 is centerline, 2 is next centerline,
	# 0 and 7 are asphalt edges, 13 and 19 are outer shoulder edges.
	for i in count:
		var base := i * VERTS_PER_STATION
		var c := deck.to_global(faces[base + 1])
		var nxt := deck.to_global(faces[base + 2])
		var nxt_ref := deck.to_global(faces[((i + 1) % count) * VERTS_PER_STATION + 1])
		var l_edge := deck.to_global(faces[base + 0])
		var r_edge := deck.to_global(faces[base + 7])
		var ol_edge := deck.to_global(faces[base + 13])
		var or_edge := deck.to_global(faces[base + 19])
		if not (c.is_finite() and nxt.is_finite() and l_edge.is_finite() and r_edge.is_finite()
				and ol_edge.is_finite() and or_edge.is_finite()):
			return _fail("Non-finite deck vertex at station %d" % i)
		if nxt.distance_to(nxt_ref) > LAYOUT_TOLERANCE:
			return _fail("Deck vertex layout mismatch at station %d" % i)
		if c.distance_to(l_edge) < 1.0 or c.distance_to(r_edge) < 1.0:
			return _fail("Invalid asphalt width at station %d" % i)
		raw_pts[i] = c
		raw_left[i] = l_edge
		raw_right[i] = r_edge
		raw_outer_l[i] = ol_edge
		raw_outer_r[i] = or_edge

	var seg_sum := 0.0
	var max_seg := 0.0
	for i in count:
		var d := raw_pts[i].distance_to(raw_pts[(i + 1) % count])
		if d <= 0.01:
			return _fail("Zero-length deck segment at station %d" % i)
		seg_sum += d
		max_seg = maxf(max_seg, d)
	if seg_sum < MIN_TOTAL_LENGTH:
		return _fail("Route too short (%.1f m)" % seg_sum)
	var avg_seg := seg_sum / count
	var close_gap := raw_pts[count - 1].distance_to(raw_pts[0])
	var gap_limit := maxf(MAX_JOIN_GAP, avg_seg * 4.0)
	if close_gap > gap_limit or max_seg > gap_limit:
		return _fail("Route is not closed (max gap %.2f m, close %.2f m)" % [max_seg, close_gap])

	# Locate the deck station closest to StartFinish.
	var fin_pos := finish.global_position
	var fin_fwd := -finish.global_basis.z
	if fin_fwd.length_squared() < 0.01:
		return _fail("Invalid StartFinish orientation")
	fin_fwd = fin_fwd.normalized()

	var fin_idx := 0
	var fin_dist_sq := INF
	for i in count:
		var d2 := raw_pts[i].distance_squared_to(fin_pos)
		if d2 < fin_dist_sq:
			fin_dist_sq = d2
			fin_idx = i
	var fin_half_w := maxf(raw_pts[fin_idx].distance_to(raw_left[fin_idx]),
		raw_pts[fin_idx].distance_to(raw_right[fin_idx]))
	if sqrt(fin_dist_sq) > maxf(fin_half_w + 2.0, 4.0):
		return _fail("StartFinish is %.1f m from the deck" % sqrt(fin_dist_sq))

	# Re-index so station 0 is StartFinish.
	points.resize(count)
	forwards.resize(count)
	rights.resize(count)
	ups.resize(count)
	distances.resize(count)
	widths.resize(count)
	left_widths.resize(count)
	right_widths.resize(count)

	var accum := 0.0
	for k in count:
		var src := (fin_idx + k) % count
		var p := raw_pts[src]
		points[k] = p
		distances[k] = accum
		accum += p.distance_to(raw_pts[(src + 1) % count])
	total_length = accum

	for k in count:
		var src := (fin_idx + k) % count
		var prev_p := points[posmod(k - 1, count)]
		var next_p := points[(k + 1) % count]
		var f := next_p - prev_p
		if f.length_squared() < 0.0001:
			return _fail("Degenerate tangent at station %d" % k)
		f = f.normalized()
		var across := raw_right[src] - raw_left[src]
		var u := across.cross(f)
		if u.length_squared() < 0.0001:
			u = Vector3.UP
		else:
			u = u.normalized()
			if u.y < 0.0:
				u = -u
			if u.y < 0.3:
				u = Vector3.UP
		var r := f.cross(u).normalized()
		forwards[k] = f
		ups[k] = u
		rights[k] = r

		var c := points[k]
		var l_lat := absf((raw_left[src] - c).dot(r))
		var r_lat := absf((raw_right[src] - c).dot(r))
		widths[k] = l_lat + r_lat

		# Use the wider of asphalt edge and outer shoulder vertices on each side.
		var left_ext := l_lat
		var right_ext := r_lat
		for extra in [raw_outer_l[src], raw_outer_r[src]]:
			var lat: float = (extra - c).dot(r)
			if lat < 0.0:
				left_ext = maxf(left_ext, -lat)
			else:
				right_ext = maxf(right_ext, lat)
		left_widths[k] = left_ext
		right_widths[k] = right_ext

	if forwards[0].dot(fin_fwd) < MIN_DIRECTION_DOT:
		return _fail("StartFinish direction disagrees with deck (dot %.2f)" % forwards[0].dot(fin_fwd))

	var slot := world.get_node_or_null("Racing/Grid/Slot01") as Node3D
	if slot:
		var slot_fwd := -slot.global_basis.z
		if slot_fwd.length_squared() >= 0.01:
			var slot_idx := find_nearest_station(slot.global_position)
			var slot_dot := forwards[slot_idx].dot(slot_fwd.normalized())
			if slot_dot < MIN_DIRECTION_DOT:
				return _fail("Grid Slot01 direction disagrees with route (dot %.2f)" % slot_dot)

	finish_position = fin_pos
	finish_forward = fin_fwd
	raw_finish_station = fin_idx
	is_valid = true
	error = ""
	return true


func find_nearest_station(world_pos: Vector3, hint: int = -1, window: int = -1) -> int:
	var n := points.size()
	if n == 0:
		return -1
	var best_idx := 0
	var best_d2 := INF
	if hint >= 0 and window > 0 and window * 2 < n:
		for offset in range(-window, window + 1):
			var i := posmod(hint + offset, n)
			var d2 := points[i].distance_squared_to(world_pos)
			if d2 < best_d2:
				best_d2 = d2
				best_idx = i
		return best_idx
	for i in n:
		var d2 := points[i].distance_squared_to(world_pos)
		if d2 < best_d2:
			best_d2 = d2
			best_idx = i
	return best_idx


func distance_at_station(station: int) -> float:
	if distances.is_empty():
		return 0.0
	return distances[posmod(station, distances.size())]


func station_at_distance(dist: float) -> int:
	var n := distances.size()
	if n == 0:
		return -1
	var target := fposmod(dist, total_length)
	var lo := 0
	var hi := n - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if distances[mid] <= target:
			lo = mid
		else:
			hi = mid - 1
	return lo


func sample_at_distance(dist: float) -> Dictionary:
	var n := points.size()
	if n == 0:
		return {}
	var d := fposmod(dist, total_length)
	var i := station_at_distance(d)
	var j := (i + 1) % n
	var seg_start := distances[i]
	var seg_end := total_length if j == 0 else distances[j]
	var t := clampf((d - seg_start) / maxf(seg_end - seg_start, 0.0001), 0.0, 1.0)
	var f := forwards[i].lerp(forwards[j], t).normalized()
	var u := ups[i].lerp(ups[j], t).normalized()
	var r := f.cross(u).normalized()
	return {
		"station": i,
		"distance": d,
		"position": points[i].lerp(points[j], t),
		"forward": f,
		"right": r,
		"up": u,
		"width": lerpf(widths[i], widths[j], t),
		"left_width": lerpf(left_widths[i], left_widths[j], t),
		"right_width": lerpf(right_widths[i], right_widths[j], t),
	}


func get_station_transform(station: int, lift: float = 0.05) -> Transform3D:
	if points.is_empty():
		return Transform3D.IDENTITY
	var i := posmod(station, points.size())
	var u := ups[i]
	var f := forwards[i].slide(u).normalized()
	return Transform3D(Basis.looking_at(f, u), points[i] + u * lift)


func signed_lateral_offset(station: int, world_pos: Vector3) -> float:
	if points.is_empty():
		return 0.0
	var i := posmod(station, points.size())
	return (world_pos - points[i]).dot(rights[i])
