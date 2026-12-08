extends Node

const THROTTLE_TIME_MS = 500
var throttle_time_registry = {}
var call_times_registry = {}


func get_call_stack_key():
	var stack = get_stack()
	var call_stack_key = stack[2].source + ":" + str(stack[2].line)
	return call_stack_key


func log(v1 = "", v2 = "", v3 = "", v4 = "", v5 = "", v6 = "", v7 = "", v8 = "", v9 = ""):
	var args = [v1, v2, v3, v4, v5, v6, v7, v8, v9]
	var print_str = args.reduce(
		func(acc, v): return acc + (str(v) + " ") if str(v).length() > 0 else acc, ""
	)
	var split = str(Time.get_ticks_msec() / 1000.0).split(".")
	var current_ms = ".000" if split.size() < 2 else split[1]

	print("[%s.%s] %s" % [Time.get_time_string_from_system(), current_ms, print_str])


func throttled_log(v1 = "", v2 = "", v3 = "", v4 = "", v5 = "", v6 = "", v7 = "", v8 = "", v9 = ""):
	var stack_key = get_call_stack_key()

	if throttle_time_registry.has(stack_key):
		if Time.get_ticks_msec() > throttle_time_registry[stack_key]:
			throttle_time_registry[stack_key] += THROTTLE_TIME_MS
			self.log(v1, v2, v3, v4, v5, v6, v7, v8, v9)
	else:
		throttle_time_registry[stack_key] = Time.get_ticks_msec() + THROTTLE_TIME_MS
		self.log(v1, v2, v3, v4, v5, v6, v7, v8, v9)


func tlog(v1 = "", v2 = "", v3 = "", v4 = "", v5 = "", v6 = "", v7 = "", v8 = "", v9 = ""):
	self.throttled_log(v1, v2, v3, v4, v5, v6, v7, v8, v9)


func log_times(
	times: int, v1 = "", v2 = "", v3 = "", v4 = "", v5 = "", v6 = "", v7 = "", v8 = "", v9 = ""
):
	var stack_key = get_call_stack_key()
	if not call_times_registry.has(stack_key):
		call_times_registry[stack_key] = 0
	if call_times_registry[stack_key] < times:
		call_times_registry[stack_key] += 1
		self.log(v1, v2, v3, v4, v5, v6, v7, v8, v9)


func log_once(v1 = "", v2 = "", v3 = "", v4 = "", v5 = "", v6 = "", v7 = "", v8 = "", v9 = ""):
	self.log_times(1, v1, v2, v3, v4, v5, v6, v7, v8, v9)


func min_max_log(value: float):
	var stack_key = get_call_stack_key()
	if not call_times_registry.has(stack_key):
		call_times_registry[stack_key] = {
			"min": value, "max": value, "last": value, "average": value, "counter": 0
		}

	if value < call_times_registry[stack_key]["min"]:
		call_times_registry[stack_key]["min"] = value

	if value > call_times_registry[stack_key]["max"]:
		call_times_registry[stack_key]["max"] = value

	call_times_registry[stack_key]["last"] = value
	call_times_registry[stack_key]["counter"] += 1

	call_times_registry[stack_key]["average"] = (
		call_times_registry[stack_key]["average"]
		+ (
			(value - call_times_registry[stack_key]["average"])
			/ call_times_registry[stack_key]["counter"]
		)
	)

	self.log("\t")
	self.log("counter:", call_times_registry[stack_key]["counter"])
	self.log("min: ", call_times_registry[stack_key]["min"])
	self.log("max: ", call_times_registry[stack_key]["max"])
	self.log("last: ", call_times_registry[stack_key]["last"])
	self.log("average: ", call_times_registry[stack_key]["average"])
