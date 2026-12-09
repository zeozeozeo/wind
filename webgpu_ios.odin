// WebGPU surface support for iOS (wgpu-native, statically linked).
#+build darwin

package wind

when ODIN_PLATFORM_SUBTARGET == .iPhone || ODIN_PLATFORM_SUBTARGET == .iPhoneSimulator {

WebGPU_Instance :: distinct rawptr
WebGPU_Surface :: distinct rawptr

@(private = "file")
WebGPU_Chained_Struct :: struct {
	next:   ^WebGPU_Chained_Struct,
	s_type: i32,
}

@(private = "file")
WebGPU_Surface_Source_Metal_Layer :: struct {
	using chain: WebGPU_Chained_Struct,
	layer:       rawptr,
}

@(private = "file")
WebGPU_Surface_Descriptor :: struct {
	next_in_chain: ^WebGPU_Chained_Struct,
	label:         string,
}

@(private = "file")
SURFACE_SOURCE_METAL_LAYER :: i32(0x00000004)

@(private = "file")
webgpu_lib: rawptr
@(private = "file")
webgpu_load_attempted: bool
@(private = "file")
webgpu_create_surface_ptr: rawptr

@(private = "file")
load_webgpu :: proc() -> bool {
	if webgpu_load_attempted {return webgpu_create_surface_ptr != nil}
	webgpu_load_attempted = true
	rtld_default := rawptr(~uintptr(1))
	webgpu_create_surface_ptr = dlsym(rtld_default, "wgpuInstanceCreateSurface")
	if webgpu_create_surface_ptr != nil {return true}
	webgpu_lib = dlopen("libwgpu_native.dylib", 2)
	if webgpu_lib == nil {return false}
	webgpu_create_surface_ptr = dlsym(webgpu_lib, "wgpuInstanceCreateSurface")
	return webgpu_create_surface_ptr != nil
}

/// Creates a WebGPU surface for an iOS window's CAMetalLayer. `instance` is
/// a wgpu-native WGPUInstance; pass it through `WebGPU_Instance(rawptr(instance))`.
window_create_surface_web_gpu :: proc(
	win: ^Window,
	instance: WebGPU_Instance,
) -> (
	surface: WebGPU_Surface,
	ok: bool,
) {
	if win == nil || instance == nil {return nil, false}
	if !load_webgpu() {return nil, false}
	layer := window_metal_layer(win)
	if layer == nil {return nil, false}
	create := (proc "c" (instance: rawptr, descriptor: ^WebGPU_Surface_Descriptor) -> rawptr)(
		webgpu_create_surface_ptr,
	)
	source := WebGPU_Surface_Source_Metal_Layer {
		chain = {s_type = SURFACE_SOURCE_METAL_LAYER},
		layer = rawptr(layer),
	}
	desc := WebGPU_Surface_Descriptor {
		next_in_chain = &source.chain,
	}
	surface = WebGPU_Surface(create(rawptr(instance), &desc))
	return surface, surface != nil
}

}
