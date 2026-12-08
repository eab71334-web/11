extends Line2D
class_name Outline

enum {
	THIN = 1,
	MEDIUM = 2,
	THICK = 3,
}

var line_width = {
	THIN: 4.0,
	MEDIUM: 5.0,
	THICK: 7.0,
}


func _init(
	_points: PackedVector2Array,
	opts := {},
):
	var _type = opts.get("type", MEDIUM)
	var color = opts.get("color", Color(0.235, 0.17, 0.2, 1))
	var _width = opts.get("width", -1.0)
	var _closed = opts.get("closed", true)

	self.width = (line_width[_type] if _width == -1 else _width)

	if _closed:
		if _points[0].distance_squared_to(_points[-1]) > 0.01:
			_points.append(_points[0])
		self.points = _points
		trim_cap_overflow()
	else:
		self.points = _points

	self.default_color = color
	self.joint_mode = Line2D.LINE_JOINT_ROUND
	self.end_cap_mode = Line2D.LINE_CAP_ROUND
	self.begin_cap_mode = Line2D.LINE_CAP_ROUND
	# self.antialiased = true


func trim_cap_overflow():
	self.points = Shapes.shorten_line(self.points.duplicate(), width / 4, width / 4)
