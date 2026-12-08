// Vulkan integration for Linux/X11.
#+build linux, freebsd, openbsd

package wind

import "core:dynlib"
import "core:strings"
import xlib "vendor:x11/xlib"

Vulkan_Instance :: distinct rawptr
Vulkan_Physical_Device :: distinct rawptr
Vulkan_Surface :: distinct u64
Vulkan_Result :: distinct i32

VULKAN_SUCCESS :: Vulkan_Result(0)

@(private = "file")
VK_STRUCTURE_TYPE_XLIB_SURFACE_CREATE_INFO_KHR :: i32(1000004000)

@(private = "file")
Xlib_Surface_Create_Info :: struct {
	s_type: i32,
	p_next: rawptr,
	flags:  u32,
	dpy:    ^xlib.Display,
	window: xlib.Window,
}

@(private = "file")
PFN_vkCreateXlibSurfaceKHR :: proc "c" (
	instance: Vulkan_Instance,
	create_info: ^Xlib_Surface_Create_Info,
	allocator: rawptr,
	surface: ^Vulkan_Surface,
) -> i32

@(private = "file")
PFN_vkGetPhysicalDeviceXlibPresentationSupportKHR :: proc "c" (
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
	dpy: ^xlib.Display,
	visual_id: xlib.VisualID,
) -> u32

@(private = "file")
vulkan_lib: dynlib.Library
@(private = "file")
vulkan_load_attempted: bool
@(private = "file")
required_extensions_xlib: [1]cstring = {"VK_KHR_xlib_surface"}

@(private = "file")
load_vulkan :: proc() -> bool {
	if vulkan_load_attempted { return vulkan_lib != nil }
	vulkan_load_attempted = true
	vulkan_lib, _ = dynlib.load_library("libvulkan.so.1")
	if vulkan_lib == nil {
		vulkan_lib, _ = dynlib.load_library("libvulkan.so")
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
	exts := &required_extensions_xlib
	when ODIN_OS == .Linux {
		if info.platform.use_wayland {
			exts = &required_extensions_wayland
		}
	}
	if count != nil { count^ = uint(len(exts^)) }
	return &exts[0]
}

window_create_surface_vulkan :: proc(win: ^Window, instance: Vulkan_Instance, surface: ^Vulkan_Surface) -> Vulkan_Result {
	if win == nil || surface == nil { return Vulkan_Result(-1) }
	when ODIN_OS == .Linux {
		if info.platform.use_wayland {
			return create_wayland_surface(win, instance, surface)
		}
	}
	proc_ptr := get_instance_proc_address_vulkan(instance, "vkCreateXlibSurfaceKHR")
	if proc_ptr == nil { return Vulkan_Result(-1) }
	create := (PFN_vkCreateXlibSurfaceKHR)(proc_ptr)
	ci := Xlib_Surface_Create_Info{
		s_type = VK_STRUCTURE_TYPE_XLIB_SURFACE_CREATE_INFO_KHR,
		dpy = info.platform.display,
		window = win.src.window,
	}
	return Vulkan_Result(create(instance, &ci, nil, surface))
}

get_physical_device_presentation_support_vulkan :: proc(
	instance: Vulkan_Instance,
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> bool {
	proc_ptr := get_instance_proc_address_vulkan(instance, "vkGetPhysicalDeviceXlibPresentationSupportKHR")
	if proc_ptr == nil { return false }
	when ODIN_OS == .Linux {
		if info.platform.use_wayland {
			return wayland_presentation_support(instance, physical_device, queue_family_index)
		}
	}
	query := (PFN_vkGetPhysicalDeviceXlibPresentationSupportKHR)(proc_ptr)
	visual := xlib.DefaultVisual(info.platform.display, info.platform.screen)
	return query(physical_device, queue_family_index, info.platform.display,
		xlib.VisualIDFromVisual(visual)) != 0
}
