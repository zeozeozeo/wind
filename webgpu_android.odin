// WebGPU surface support for Android NativeActivity (wgpu-native, loaded dynamically).
#+build linux

package wind

import "core:dynlib"

when ODIN_PLATFORM_SUBTARGET == .Android {
WebGPU_Instance :: distinct rawptr
WebGPU_Surface :: distinct rawptr

@(private = "file")
WebGPU_Chained_Struct :: struct {
	next:   ^WebGPU_Chained_Struct,
	s_type: i32,
}

@(private = "file")
WebGPU_Surface_Source_Android_Native_Window :: struct {
	using chain: WebGPU_Chained_Struct,
	window:      rawptr, // ANativeWindow*
}

@(private = "file")
WebGPU_Surface_Descriptor :: struct {
	next_in_chain: ^WebGPU_Chained_Struct,
	label:         string,
}

@(private = "file")
SURFACE_SOURCE_ANDROID_NATIVE_WINDOW :: i32(0x00000008)

@(private = "file")
webgpu_lib: dynlib.Library
@(private = "file")
webgpu_load_attempted: bool
@(private = "file")
webgpu_create_surface_ptr: rawptr
@(private = "file")
webgpu_acquired_window: rawptr

android_release_webgpu_window :: proc() {
	if webgpu_acquired_window != nil {
		ANativeWindow_release((^ANativeWindow)(webgpu_acquired_window))
		webgpu_acquired_window = nil
	}
}

@(private = "file")
load_webgpu :: proc() -> bool {
	if webgpu_load_attempted {return webgpu_lib != nil}
	webgpu_load_attempted = true
	webgpu_lib, _ = dynlib.load_library("libwgpu_native.so")
	if webgpu_lib == nil {return false}
	webgpu_create_surface_ptr, _ = dynlib.symbol_address(
		webgpu_lib,
		"wgpuInstanceCreateSurface",
	)
	return webgpu_create_surface_ptr != nil
}

/// Creates a WebGPU surface for an Android NativeActivity window. `instance` is
/// a wgpu-native WGPUInstance; pass it through `WebGPU_Instance(rawptr(instance))`.
window_create_surface_web_gpu :: proc(
	win: ^Window,
	instance: WebGPU_Instance,
) -> (
	surface: WebGPU_Surface,
	ok: bool,
) {
	if win == nil || win.src.window == nil || instance == nil {return nil, false}
	if !load_webgpu() {return nil, false}

	android_release_webgpu_window()
	ANativeWindow_acquire(win.src.window)
	webgpu_acquired_window = rawptr(win.src.window)

	create := (proc "c" (instance: rawptr, descriptor: ^WebGPU_Surface_Descriptor) -> rawptr)(
		webgpu_create_surface_ptr,
	)

	source := WebGPU_Surface_Source_Android_Native_Window {
		chain = {s_type = SURFACE_SOURCE_ANDROID_NATIVE_WINDOW},
		window = rawptr(win.src.window),
	}
	desc := WebGPU_Surface_Descriptor {
		next_in_chain = &source.chain,
	}
	surface = WebGPU_Surface(create(rawptr(instance), &desc))
	if surface == nil {android_release_webgpu_window()}
	return surface, surface != nil
}
}
