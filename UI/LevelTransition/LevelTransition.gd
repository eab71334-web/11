extends CanvasLayer

class_name LevelTransition

@onready var container: Control = $Container

const MAX_ROW_HEIGHT = 300
const ROW_INSET = 100

var rows: Array[Node2D] = []
var springs: Array[Spring] = []
var main_color: Color = Color("FFEAAB")

var transition_state = "IN"

signal screen_covered
signal completed


func _ready():
	generate_rows()
	update_positions()


func _process(_delta):
	update_positions()

	if transition_completed():
		if transition_state == "IN":
			transition_state = "OUT"
			screen_covered.emit()
		else:
			completed.emit()


func set_main_color(color: Color):
	main_color = color


func update_positions():
	for i in springs.size():
		rows[i].position = springs[i].get_value()


func generate_rows():
	var num_rows: int = ceil((container.size.y) / MAX_ROW_HEIGHT)
	var row_height = container.size.y / num_rows

	for i in num_rows:
		var row = Node2D.new()
		var polygon = Polygon2D.new()
		var row_width = container.size.x + MAX_ROW_HEIGHT
		polygon.polygon = Shapes.rounded_rectangle(row_width, row_height, (row_height / 2.0) - 2)
		var shade = sin(i * PI / 2) * 0.2
		polygon.color = (
			main_color.lightened(shade) if shade > 0 else main_color.darkened(-shade * 0.25)
		)

		row.add_child(polygon, true)
		rows.append(row)
		container.add_child(row, true)

		var spring = (
			Spring
			. new(
				{
					add_to = self,
					start = Vector2(-(row_width + ROW_INSET), (i + 0.5) * row_height),
					target = Vector2(container.size.x / 2, (i + 0.5) * row_height),
					delay = i * 0.03,
				}
			)
		)
		springs.append(spring)


func transition_out():
	for i in springs.size():
		var in_spring = springs[i]
		var out_spring = (
			Spring
			. new(
				{
					add_to = self,
					start = in_spring.get_value(),
					target =
					Vector2(
						container.size.x + ((container.size.x + MAX_ROW_HEIGHT + ROW_INSET) / 2),
						in_spring.target.y
					),
					delay = i * 0.03,
				}
			)
		)
		springs[i] = out_spring
		in_spring.queue_free()


func transition_completed():
	return abs(springs[-1].get_value().x - springs[-1].target.x) < 25
