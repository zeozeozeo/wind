// Vulkan integration for macOS via MoltenVK.
#+build darwin

package wind

import "core:dynlib"
import "core:strings"

Vulkan_Instance :: distinct rawptr
Vulkan_Physical_Device :: distinct rawptr
Vulkan_Surface :: distinct u64
Vulkan_Result :: distinct i32

VULKAN_SUCCESS :: Vulkan_Result(0)

@(private = "file")
VK_STRUCTURE_TYPE_MACOS_SURFACE_CREATE_INFO_MVK :: i32(1000011000)
@(private = "file")
VK_STRUCTURE_TYPE_METAL_SURFACE_CREATE_INFO_EXT :: i32(1000217000)

@(private = "file")
Metal_Surface_Create_Info_EXT :: struct {
	s_type: i32,
	p_next: rawptr,
	flags:  u32,
	layer:  rawptr,
}

@(private = "file")
MacOS_Surface_Create_Info_MVK :: struct {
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
PFN_vkCreateMacOSSurfaceMVK :: proc "c" (
	instance: Vulkan_Instance,
	create_info: ^MacOS_Surface_Create_Info_MVK,
	allocator: rawptr,
	surface: ^Vulkan_Surface,
) -> i32

@(private = "file")
vulkan_lib: dynlib.Library
@(private = "file")
vulkan_load_attempted: bool
@(private = "file")
required_extensions: [1]cstring = {"VK_EXT_metal_surface"}

@(private = "file")
load_vulkan :: proc() -> bool {
	if vulkan_load_attempted { return vulkan_lib != nil }
	vulkan_load_attempted = true
	vulkan_lib, _ = dynlib.load_library("libvulkan.dylib")
	if vulkan_lib == nil {
		vulkan_lib, _ = dynlib.load_library("libvulkan.1.dylib")
	}
	if vulkan_lib == nil {
		vulkan_lib, _ = dynlib.load_library("libMoltenVK.dylib")
	}
	return vulkan_lib != nil
}

get_instance_proc_address_vulkan :: proc(instance: Vulkan_Instance, procname: string) -> Proc {
	if !load_vulkan() { return nil }
	ptr, found := dynlib.symbol_address(vulkan_lib, "vkGetInstanceProcAddr")
	if !found { return nil }
	get_proc := (proc "c" (instance: Vulkan_Instance, name: cstring) -> rawptr)(ptr)
	name := strings.clone_to_cstring(procname, context.temp_allocator)
	return Proc(get_proc(instance, name))
}

get_required_instance_extensions_vulkan :: proc(count: ^uint) -> [^]cstring {
	if count != nil { count^ = uint(len(required_extensions)) }
	return &required_extensions[0]
}

window_create_surface_vulkan :: proc(win: ^Window, instance: Vulkan_Instance, surface: ^Vulkan_Surface) -> Vulkan_Result {
	if win == nil || surface == nil { return Vulkan_Result(-1) }

	proc_ptr := get_instance_proc_address_vulkan(instance, "vkCreateMetalSurfaceEXT")
	if proc_ptr != nil {
		layer := window_get_metal_layer(win)
		if layer == nil { return Vulkan_Result(-1) }
		create := (PFN_vkCreateMetalSurfaceEXT)(proc_ptr)
		ci := Metal_Surface_Create_Info_EXT{
			s_type = VK_STRUCTURE_TYPE_METAL_SURFACE_CREATE_INFO_EXT,
			layer = rawptr(layer),
		}
		return Vulkan_Result(create(instance, &ci, nil, surface))
	}

	proc_ptr = get_instance_proc_address_vulkan(instance, "vkCreateMacOSSurfaceMVK")
	if proc_ptr == nil { return Vulkan_Result(-1) }
	create := (PFN_vkCreateMacOSSurfaceMVK)(proc_ptr)
	ci := MacOS_Surface_Create_Info_MVK{
		s_type = VK_STRUCTURE_TYPE_MACOS_SURFACE_CREATE_INFO_MVK,
		view = rawptr(win.src.view),
	}
	return Vulkan_Result(create(instance, &ci, nil, surface))
}

get_physical_device_presentation_support_vulkan :: proc(
	instance: Vulkan_Instance,
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> bool {
	// MoltenVK exposes no platform-specific queue presentation-support query
	// (unlike Xlib/Win32). Callers must create a surface and use
	// vkGetPhysicalDeviceSurfaceSupportKHR instead.
	_, _, _ = instance, physical_device, queue_family_index
	return false
}
