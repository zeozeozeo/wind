// WebGPU surface support for the browser/WASM backend.
#+build js

package wind

import wgpu "vendor:wgpu"

WebGPU_Instance :: distinct rawptr
WebGPU_Surface :: distinct rawptr

/// Creates a WebGPU surface for the canvas used by the WASM backend.
/// `instance` is a WGPUInstance; pass it through `WebGPU_Instance(rawptr(instance))`.
window_create_surface_web_gpu :: proc(win: ^Window, instance: WebGPU_Instance) -> WebGPU_Surface {
	if win == nil || instance == nil { return nil }

	source := wgpu.SurfaceSourceCanvasHTMLSelector{
		chain = {sType = .SurfaceSourceCanvasHTMLSelector},
		selector = "#canvas",
	}
	desc := wgpu.SurfaceDescriptor{nextInChain = &source.chain}
	return WebGPU_Surface(wgpu.InstanceCreateSurface(wgpu.Instance(rawptr(instance)), &desc))
}
