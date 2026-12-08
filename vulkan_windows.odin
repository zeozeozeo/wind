// Vulkan integration for Windows.
#+build windows

package wind

import "core:dynlib"
import "core:strings"

Vulkan_Instance :: distinct rawptr
Vulkan_Physical_Device :: distinct rawptr
Vulkan_Surface :: distinct u64
Vulkan_Result :: distinct i32

VULKAN_SUCCESS :: Vulkan_Result(0)

@(private = "file")
VK_STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR :: i32(1000009000)

@(private = "file")
Win32_Surface_Create_Info :: struct {
	s_type:    i32,
	p_next:    rawptr,
	flags:     u32,
	hinstance: rawptr,
	hwnd:      rawptr,
}

@(private = "file")
PFN_vkCreateWin32SurfaceKHR :: proc "c" (
	instance: Vulkan_Instance,
	create_info: ^Win32_Surface_Create_Info,
	allocator: rawptr,
	surface: ^Vulkan_Surface,
) -> i32

@(private = "file")
PFN_vkGetPhysicalDeviceWin32PresentationSupportKHR :: proc "c" (
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> u32

@(private = "file")
vulkan_lib: dynlib.Library
@(private = "file")
vulkan_load_attempted: bool
@(private = "file")
required_extensions: [1]cstring = {"VK_KHR_win32_surface"}

@(private = "file")
load_vulkan :: proc() -> bool {
	if vulkan_load_attempted {return vulkan_lib != nil}
	vulkan_load_attempted = true
	vulkan_lib, _ = dynlib.load_library("vulkan-1.dll")
	return vulkan_lib != nil
}

instance_proc_address_vulkan :: proc(instance: Vulkan_Instance, procname: string) -> rawptr {
	if !load_vulkan() {return nil}
	ptr, found := dynlib.symbol_address(vulkan_lib, "vkGetInstanceProcAddr")
	if !found {return nil}
	get_proc := (proc "c" (instance: Vulkan_Instance, name: cstring) -> rawptr)(ptr)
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
	proc_ptr := instance_proc_address_vulkan(instance, "vkCreateWin32SurfaceKHR")
	if proc_ptr == nil {return {}, Vulkan_Result(-1)}
	create := (PFN_vkCreateWin32SurfaceKHR)(proc_ptr)
	ci := Win32_Surface_Create_Info {
		s_type    = VK_STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR,
		hinstance = rawptr(info.platform.instance),
		hwnd      = rawptr(win.src.window),
	}
	result = Vulkan_Result(create(instance, &ci, nil, &surface))
	return
}

physical_device_presentation_support_vulkan :: proc(
	instance: Vulkan_Instance,
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> bool {
	proc_ptr := instance_proc_address_vulkan(
		instance,
		"vkGetPhysicalDeviceWin32PresentationSupportKHR",
	)
	if proc_ptr == nil {return false}
	query := (PFN_vkGetPhysicalDeviceWin32PresentationSupportKHR)(proc_ptr)
	return query(physical_device, queue_family_index) != 0
}
