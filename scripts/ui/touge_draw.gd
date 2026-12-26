class_name TougeDraw
extends RefCounted
## Shared geometry and drawing helpers for Touge Dusk chamfered HUD surfaces.


static func chamfer_rect(size: Vector2, cuts: Vector4) -> PackedVector2Array:
	## Builds a clockwise chamfered polygon with corner cut sizes (tl, tr, br, bl).
	var w := maxf(size.x, 4.0)
	var h := maxf(size.y, 4.0)
	var cap := minf(w, h) * 0.45
	var tl := minf(maxf(cuts.x, 0.0), cap)
	var tr := minf(maxf(cuts.y, 0.0), cap)
	var br := minf(maxf(cuts.z, 0.0), cap)
	var bl := minf(maxf(cuts.w, 0.0), cap)
	var pts := PackedVector2Array()
	if tl > 0.0:
		pts.append(Vector2(0.0, tl))
		pts.append(Vector2(tl, 0.0))
	else:
		pts.append(Vector2.ZERO)
	if tr > 0.0:
		pts.append(Vector2(w - tr, 0.0))
		pts.append(Vector2(w, tr))
	else:
		pts.append(Vector2(w, 0.0))
	if br > 0.0:
		pts.append(Vector2(w, h - br))
		pts.append(Vector2(w - br, h))
	else:
		pts.append(Vector2(w, h))
	if bl > 0.0:
		pts.append(Vector2(bl, h))
		pts.append(Vector2(0.0, h - bl))
	else:
		pts.append(Vector2(0.0, h))
	return pts


static func draw_chamfer_box(
	canvas: CanvasItem,
	size: Vector2,
	cuts: Vector4,
	left_col: Color,
	right_col: Color,
	border_col: Color,
	border_width: float = 1.4
) -> PackedVector2Array:
	## Draws a horizontally graded chamfered polygon with an antialiased outline.
	var pts := chamfer_rect(size, cuts)
	var w := maxf(size.x, 1.0)
	var vcols := PackedColorArray()
	vcols.resize(pts.size())
	for i in pts.size():
		vcols[i] = left_col.lerp(right_col, clampf(pts[i].x / w, 0.0, 1.0))
	canvas.draw_polygon(pts, vcols)
	if border_width > 0.0 and border_col.a > 0.001:
		var loop := pts.duplicate()
		loop.append(pts[0])
		canvas.draw_polyline(loop, border_col, border_width, true)
	return pts
