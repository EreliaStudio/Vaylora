class_name VoxelCallablePass
extends VoxelGenerationPass
## Wraps a GDScript Callable as a generator pass: `VoxelCallablePass.new("rivers", func(ctx): ...)`.

var callable: Callable


func _init(p_name: String = "callable", p_callable: Callable = Callable()) -> void:
	pass_name = p_name
	callable = p_callable


func apply(context: VoxelGenerationContext) -> void:
	if callable.is_valid():
		callable.call(context)
