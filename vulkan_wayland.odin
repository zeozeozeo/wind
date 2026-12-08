// Vulkan integration for Linux/Wayland.
#+build linux

package wind

when ODIN_PLATFORM_SUBTARGET != .Android {
@(private = "file")
VK_STRUCTURE_TYPE_WAYLAND_SURFACE_CREATE_INFO_KHR :: i32(1000006000)

@(private = "file")
Wayland_Surface_Create_Info :: struct {
	s_type:  i32,
	p_next:  rawptr,
	flags:   u32,
	display: ^Wl_Display,
	surface: ^Wl_Surface,
}

@(private = "file")
PFN_vkCreateWaylandSurfaceKHR :: proc "c" (
	instance: Vulkan_Instance,
	create_info: ^Wayland_Surface_Create_Info,
	allocator: rawptr,
	surface: ^Vulkan_Surface,
) -> i32

@(private = "file")
PFN_vkGetPhysicalDeviceWaylandPresentationSupportKHR :: proc "c" (
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
	display: ^Wl_Display,
) -> u32

@(private)
required_extensions_wayland: [1]cstring = {"VK_KHR_wayland_surface"}

@(private)
create_wayland_surface :: proc(
	win: ^Window,
	instance: Vulkan_Instance,
	surface: ^Vulkan_Surface,
) -> Vulkan_Result {
	proc_ptr := instance_proc_address_vulkan(instance, "vkCreateWaylandSurfaceKHR")
	if proc_ptr == nil {return Vulkan_Result(-1)}
	create := (PFN_vkCreateWaylandSurfaceKHR)(proc_ptr)
	ci := Wayland_Surface_Create_Info {
		s_type  = VK_STRUCTURE_TYPE_WAYLAND_SURFACE_CREATE_INFO_KHR,
		display = info.platform.wl_display,
		surface = win.src.wl_surface,
	}
	return Vulkan_Result(create(instance, &ci, nil, surface))
}

@(private)
wayland_presentation_support :: proc(
	instance: Vulkan_Instance,
	physical_device: Vulkan_Physical_Device,
	queue_family_index: u32,
) -> bool {
	proc_ptr := instance_proc_address_vulkan(
		instance,
		"vkGetPhysicalDeviceWaylandPresentationSupportKHR",
	)
	if proc_ptr == nil {return false}
	query := (PFN_vkGetPhysicalDeviceWaylandPresentationSupportKHR)(proc_ptr)
	return query(physical_device, queue_family_index, info.platform.wl_display) != 0
}
}
