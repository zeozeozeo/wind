// WebGPU surface support for the browser/WASM backend.
#+build js

package wind

import wgpu "vendor:wgpu"

WebGPU_Instance :: distinct rawptr
WebGPU_Surface :: distinct rawptr

/// Creates a WebGPU surface for the canvas used by the WASM backend.
/// `instance` is a WGPUInstance; pass it through `WebGPU_Instance(rawptr(instance))`.
window_create_surface_web_gpu :: proc(
	win: ^Window,
	instance: WebGPU_Instance,
) -> (
	surface: WebGPU_Surface,
	ok: bool,
) {
	if win == nil || instance == nil {return nil, false}

	source := wgpu.SurfaceSourceCanvasHTMLSelector {
		chain = {sType = .SurfaceSourceCanvasHTMLSelector},
		selector = "#canvas",
	}
	desc := wgpu.SurfaceDescriptor {
		nextInChain = &source.chain,
	}
	surface = WebGPU_Surface(wgpu.InstanceCreateSurface(wgpu.Instance(rawptr(instance)), &desc))
	return surface, surface != nil
}
