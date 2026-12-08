// DirectX swap-chain integration for Windows.
#+build windows

package wind

import win "core:sys/windows"
import dxgi "vendor:directx/dxgi"

/// Creates a DXGI swap chain for the window. `result` is 0 on success, -2 on failure.
window_create_swap_chain_direct_x :: proc(
	win_: ^Window,
	factory: ^dxgi.IFactory,
	device: ^dxgi.IUnknown,
) -> (
	swapchain: ^dxgi.ISwapChain,
	result: i32,
) {
	if win_ == nil || factory == nil || device == nil {return nil, -2}

	desc := dxgi.SWAP_CHAIN_DESC{}
	desc.BufferCount = 2
	desc.BufferDesc.Width = u32(win_.w)
	desc.BufferDesc.Height = u32(win_.h)
	desc.BufferDesc.Format = .R8G8B8A8_UNORM
	desc.BufferUsage = {.RENDER_TARGET_OUTPUT}
	desc.OutputWindow = win_.src.window
	desc.SampleDesc.Count = 1
	desc.SampleDesc.Quality = 0
	desc.Windowed = win.TRUE
	desc.Flags = {.ALLOW_MODE_SWITCH}

	hr := factory.CreateSwapChain(factory, device, &desc, &swapchain)
	if hr < 0 {
		debug_report(.Error, .DirectX, "Failed to create DirectX swap chain")
		return nil, -2
	}
	return swapchain, 0
}
