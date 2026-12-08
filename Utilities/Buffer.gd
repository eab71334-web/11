class_name Buffer

var size: int
var default_value = 0
var buffer = []
var current_index = 0
var last_value = -1


func _init(params: Dictionary):
	self.size = params.get("size", 0)
	self.default_value = params.get("default_value", 0)

	buffer.resize(size)
	buffer.fill(default_value)


func get_average():
	var sum = 0
	for i in range(size):
		var value = buffer[i]

		if buffer[i] is Vector2:
			value = buffer[i].length()

		sum += value

	return sum / size


func append(value: Variant):
	buffer[current_index] = value

	current_index = (current_index + 1) % size
	last_value = value


func clear():
	buffer.fill(default_value)


class BooleanBuffer:
	extends Buffer

	func is_truthy():
		return buffer.all(func(v): return v == true)
