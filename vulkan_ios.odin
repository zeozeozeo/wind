// Vulkan integration for iOS via MoltenVK.
#+build darwin

package wind

import "core:strings"

when ODIN_PLATFORM_SUBTARGET == .iPhone || ODIN_PLATFORM_SUBTARGET == .iPhoneSimulator {

Vulkan_Instance :: distinct rawptr
Vulkan_Physical_Device :: distinct rawptr
Vulkan_Surface :: distinct u64
Vulkan_Result :: distinct i32

VULKAN_SUCCESS :: Vulkan_Result(0)

@(private = "file")
VK_STRUCTURE_TYPE_METAL_SURFACE_CREATE_INFO_EXT :: i32(1000217000)
@(private = "file")
VK_STRUCTURE_TYPE_IOS_SURFACE_CREATE_INFO_MVK :: i32(1000012000)

@(private = "file")
Metal_Surface_Create_Info_EXT :: struct {
	s_type: i32,
	p_next: rawptr,
	flags:  u32,
	layer:  rawptr,
}

@(private = "file")
IOS_Surface_Create_Info_MVK :: struct {
	s_type: i32,
	p_next: rawptr,
	flags:  u32,
	view:   rawptr,
}

@(private = "file")
PFN_vkCreateMetalSurfaceEXT :: proc "c" (
	instance: Vulkan_Instance,
	create_info: ^Metal_Surface_Create_Info_EXT,
	allocator: rawptr,
	surface: ^Vulkan_Surface,
) -> i32

@(private = "file")
PFN_vkCreateIOSSurfaceMVK :: proc "c" (
	instance: Vulkan_Instance,
	create_info: ^IOS_Surface_Create_Info_MVK,
	allocator: rawptr,
	surface: ^Vulkan_Surface,
) -> i32

@(private = "file")
vulkan_lib: rawptr
@(private = "file")
vulkan_load_attempted: bool
@(private = "file")
vulkan_get_proc_addr: rawptr
@(private = "file")
required_extensions: [1]cstring = {"VK_EXT_metal_surface"}

@(private = "file")
load_vulkan :: proc() -> bool {
	if vulkan_load_attempted {return vulkan_get_proc_addr != nil}
	vulkan_load_attempted = true
	rtld_default := rawptr(~uintptr(1))
	vulkan_get_proc_addr = dlsym(rtld_default, "vkGetInstanceProcAddr")
	if vulkan_get_proc_addr != nil {return true}
	for path in ([?]cstring{"libvulkan.dylib", "libMoltenVK.dylib", "MoltenVK.framework/MoltenVK"}) {
		vulkan_lib = dlopen(path, 2)
		if vulkan_lib == nil {continue}
		vulkan_get_proc_addr = dlsym(vulkan_lib, "vkGetInstanceProcAddr")
		if vulkan_get_proc_addr != nil {return true}
	}
	return false
}

instance_proc_address_vulkan :: proc(instance: Vulkan_Instance, procname: string) -> rawptr {
	if !load_vulkan() {return nil}
	get_proc := (proc "c" (instance: Vulkan_Instance, name: cstring) -> rawptr)(vulkan_get_proc_addr)
	name := strings.clone_to_cstring(procname, context.temp_allocator)
	return get_proc(instance, name)
}

required_instance_extensions_vulkan :: proc() -> []cstring {
	return required_extensions[:]
}

window_create_surface_vulkan :: proc(
	win: ^Window,
	instance: Vulkan_Instance,
) -> (
	surface: Vulkan_Surface,
	result: Vulkan_Result,
) {
	if win == nil {return {}, Vulkan_Result(-1)}

	proc_ptr := instance_proc_address_vulkan(instance, "vkCreateMetalSurfaceEXT")
	if proc_ptr != nil {
		layer := window_metal_layer(win)
		if layer == nil {return {}, Vulkan_Result(-1)}
		create := (PFN_vkCreateMetalSurfaceEXT)(proc_ptr)
		ci := Metal_Surface_Create_Info_EXT {
			s_type = VK_STRUCTURE_TYPE_METAL_SURFACE_CREATE_INFO_EXT,
			layer  = rawptr(layer),
		}
		result = Vulkan_Result(create(instance, &ci, nil, &surface))
		return
	}

	proc_ptr = instance_proc_address_vulkan(instance, "vkCreateIOSSurfaceMVK")
	if proc_ptr == nil {return {}, Vulkan_Result(-1)}
	create := (PFN_vkCreateIOSSurfaceMVK)(proc_ptr)
	ci := IOS_Surface_Create_Info_MVK {
		s_type = VK_STRUCTURE_TYPE_IOS_SURFACE_CREATE_INFO_MVK,
		view   = window_view_ios(win),
	}
	result = Vulkan_Result(create(instance, &ci, nil, &surface))
	return
}

physical_device_presentation_support_vulkan :: proc(
	instance: Vulkan_Instance,
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> bool {
	_, _, _ = instance, physical_device, queue_family_index
	return false
}

}
