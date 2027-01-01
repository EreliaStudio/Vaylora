#include <gdextension_interface.h>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/defs.hpp>
#include <godot_cpp/godot.hpp>

#include "content/voxel_content.hpp"
#include "model/voxel_model.hpp"
#include "world/voxel_world.hpp"

using namespace godot;

void initialize_voxel_framework_module(ModuleInitializationLevel p_level)
{
	if (p_level != MODULE_INITIALIZATION_LEVEL_SCENE)
	{
		return;
	}
	ClassDB::register_class<vx::VoxelShape>();
	ClassDB::register_class<vx::VoxelMaterial>();
	ClassDB::register_class<vx::VoxelCollisionShape>();
	ClassDB::register_class<vx::VoxelDefinition>();
	ClassDB::register_class<vx::VoxelRegistry>();
	ClassDB::register_class<vx::VoxelModelPart>();
	ClassDB::register_class<vx::VoxelModel>();
	ClassDB::register_class<vx::VoxelAnimation>();
	ClassDB::register_class<vx::VoxelWorld>();
}

void uninitialize_voxel_framework_module(ModuleInitializationLevel p_level)
{
	(void)p_level;
}

extern "C"
{
	GDExtensionBool GDE_EXPORT voxel_framework_library_init(
		GDExtensionInterfaceGetProcAddress p_get_proc_address,
		GDExtensionClassLibraryPtr p_library,
		GDExtensionInitialization *r_initialization)
	{
		godot::GDExtensionBinding::InitObject init_obj(p_get_proc_address, p_library, r_initialization);
		init_obj.register_initializer(initialize_voxel_framework_module);
		init_obj.register_terminator(uninitialize_voxel_framework_module);
		init_obj.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
		return init_obj.init();
	}
}
