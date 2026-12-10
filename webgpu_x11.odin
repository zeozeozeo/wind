// WebGPU surface support for Linux/X11 (wgpu-native, loaded dynamically).
#+build linux, freebsd, openbsd

package wind

import "core:dynlib"

when ODIN_PLATFORM_SUBTARGET != .Android {
WebGPU_Instance :: distinct rawptr
WebGPU_Surface :: distinct rawptr

@(private = "file")
WebGPU_Chained_Struct :: struct {
	next:   ^WebGPU_Chained_Struct,
	s_type: i32,
}

@(private = "file")
WebGPU_Surface_Source_Xlib_Window :: struct {
	using chain: WebGPU_Chained_Struct,
	display:     rawptr,
	window:      u64,
}

@(private = "file")
WebGPU_Surface_Source_Wayland_Surface :: struct {
	using chain: WebGPU_Chained_Struct,
	display:     rawptr,
	surface:     rawptr,
}

@(private = "file")
WebGPU_Surface_Descriptor :: struct {
	next_in_chain: ^WebGPU_Chained_Struct,
	label:         string,
}

@(private = "file")
SURFACE_SOURCE_XLIB_WINDOW :: i32(0x00000006)
SURFACE_SOURCE_WAYLAND_SURFACE :: i32(0x00000007)

@(private = "file")
webgpu_lib: dynlib.Library
@(private = "file")
webgpu_load_attempted: bool
@(private = "file")
webgpu_create_surface_ptr: rawptr

@(private = "file")
load_webgpu :: proc() -> bool {
	if webgpu_load_attempted {return webgpu_lib != nil}
	webgpu_load_attempted = true
	webgpu_lib, _ = dynlib.load_library("libwgpu_native.so")
	if webgpu_lib == nil {
		webgpu_lib, _ = dynlib.load_library("libwgpu_native.so.1")
	}
	if webgpu_lib == nil {return false}
	webgpu_create_surface_ptr, _ = dynlib.symbol_address(
		webgpu_lib,
		"wgpuInstanceCreateSurface",
	)
	return webgpu_create_surface_ptr != nil
}

/// Creates a WebGPU surface for an X11 window. `instance` is a wgpu-native
/// WGPUInstance; pass it through `WebGPU_Instance(rawptr(instance))`.
window_create_surface_web_gpu :: proc(
	win: ^Window,
	instance: WebGPU_Instance,
) -> (
	surface: WebGPU_Surface,
	ok: bool,
) {
	if win == nil || instance == nil {return nil, false}
	if !load_webgpu() {return nil, false}

	create := (proc "c" (instance: rawptr, descriptor: ^WebGPU_Surface_Descriptor) -> rawptr)(
		webgpu_create_surface_ptr,
	)

	when ODIN_OS == .Linux {
		if info.platform.use_wayland {
			source := WebGPU_Surface_Source_Wayland_Surface {
				chain = {s_type = SURFACE_SOURCE_WAYLAND_SURFACE},
				display = rawptr(info.platform.wl_display),
				surface = rawptr(win.src.wl_surface),
			}
			desc := WebGPU_Surface_Descriptor {
				next_in_chain = &source.chain,
			}
			surface = WebGPU_Surface(create(rawptr(instance), &desc))
			return surface, surface != nil
		}
	}

	source := WebGPU_Surface_Source_Xlib_Window {
		chain = {s_type = SURFACE_SOURCE_XLIB_WINDOW},
		display = rawptr(info.platform.display),
		window = u64(win.src.window),
	}
	desc := WebGPU_Surface_Descriptor {
		next_in_chain = &source.chain,
	}
	surface = WebGPU_Surface(create(rawptr(instance), &desc))
	return surface, surface != nil
}
}
