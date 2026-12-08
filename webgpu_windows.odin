// WebGPU surface support for Windows (wgpu-native, loaded dynamically).
#+build windows

package wind

import "core:dynlib"
import win "core:sys/windows"

WebGPU_Instance :: distinct rawptr
WebGPU_Surface :: distinct rawptr

@(private = "file")
WebGPU_Chained_Struct :: struct {
	next:   ^WebGPU_Chained_Struct,
	s_type: i32,
}

@(private = "file")
WebGPU_Surface_Source_Windows_HWND :: struct {
	using chain: WebGPU_Chained_Struct,
	hinstance:   rawptr,
	hwnd:        rawptr,
}

@(private = "file")
WebGPU_Surface_Descriptor :: struct {
	next_in_chain: ^WebGPU_Chained_Struct,
	label:         string,
}

@(private = "file")
SURFACE_SOURCE_WINDOWS_HWND :: i32(0x00000005)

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
	webgpu_lib, _ = dynlib.load_library("wgpu_native.dll")
	if webgpu_lib == nil {return false}
	webgpu_create_surface_ptr, _ = dynlib.symbol_address(webgpu_lib, "wgpuInstanceCreateSurface")
	return webgpu_create_surface_ptr != nil
}

/// Creates a WebGPU surface for a Win32 window. `instance` is a wgpu-native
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
	source := WebGPU_Surface_Source_Windows_HWND {
		chain = {s_type = SURFACE_SOURCE_WINDOWS_HWND},
		hinstance = rawptr(info.platform.instance),
		hwnd = rawptr(win.src.window),
	}
	desc := WebGPU_Surface_Descriptor {
		next_in_chain = &source.chain,
	}
	surface = WebGPU_Surface(create(rawptr(instance), &desc))
	return surface, surface != nil
}
