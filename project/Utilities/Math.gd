class_name Math


static func stepped_remapped_clamped(
	value: float, from_min: float, from_max: float, to_min: float, to_max: float, step: float
):
	var remapped_value = Math.remap_clamped(value, from_min, from_max, to_min, to_max)
	if remapped_value < to_min + step:
		return to_min
	else:
		return min(to_max, to_min + step * round((remapped_value - to_min) / step))


static func remap_clamped(
	value: float, from_min: float, from_max: float, to_min: float, to_max: float
):
	var clamped_value = clamp(value, from_min, from_max)
	return remap(clamped_value, from_min, from_max, to_min, to_max)


static func angle_diff(from, to):
	return fposmod(to - from + PI, PI * 2) - PI


static func are_vectors_close(v1: Vector2, v2: Vector2, threshold: float) -> bool:
	return v1.distance_to(v2) < threshold


static func is_number_within_threshold(value: float, target: float, threshold: float) -> bool:
	return abs(value - target) < threshold


static func weighted_random_index(weights: Array = []):
	var total_weight = 0
	for weight in weights:
		total_weight += weight
	var random_value = randi() % total_weight
	for i in range(weights.size()):
		random_value -= weights[i]
		if random_value < 0:
			return i
	return -1
