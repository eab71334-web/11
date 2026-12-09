extends Node

## iOS-only workaround: Apple's OpenGL ES shader compiler crashes (segfault in
## glpIsCaseStatementNode) when Godot builds the GPU particle shaders. Until
## particles are swapped for a CPU-based version, GPUParticles2D never get to
## emit on iOS so the shader is never compiled. Other platforms are untouched.

var _tracked: Array[GPUParticles2D] = []


func _ready():
	if not OS.has_feature("ios"):
		set_process(false)
		return

	get_tree().node_added.connect(_on_node_added)
	RenderingServer.frame_pre_draw.connect(_silence_all)


func _on_node_added(node: Node):
	if node is GPUParticles2D:
		_tracked.append(node)
		node.emitting = false


func _silence_all():
	var i := _tracked.size() - 1
	while i >= 0:
		var p := _tracked[i]
		if not is_instance_valid(p):
			_tracked.remove_at(i)
		elif p.emitting:
			p.emitting = false
		i -= 1
