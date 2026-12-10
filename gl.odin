// OpenGL and EGL context API.
package wind

import "core:strings"

GL_Release_Behavior :: enum i32 {
	Flush,
	None,
}

GL_Profile :: enum i32 {
	Core,
	Forward_Compatibility,
	Compatibility,
	ES,
	Web,
}

GL_Renderer :: enum i32 {
	Accelerated,
	Software,
}

/// Hints used when creating an OpenGL or EGL context.
GL_Hints :: struct {
	stencil:          i32,
	samples:          i32,
	stereo:           i32,
	aux_buffers:      i32,
	double_buffer:    i32,
	red:              i32,
	green:            i32,
	blue:             i32,
	alpha:            i32,
	depth:            i32,
	accum_red:        i32,
	accum_green:      i32,
	accum_blue:       i32,
	accum_alpha:      i32,
	srgb:             bool,
	robustness:       bool,
	debug:            bool,
	no_error:         bool,
	release_behavior: GL_Release_Behavior,
	profile:          GL_Profile,
	major:            i32,
	minor:            i32,
	share:            ^GL_Context,
	share_egl:        rawptr,
	renderer:         GL_Renderer,
}

DEFAULT_GL_HINTS :: GL_Hints {
	double_buffer = 1,
	red           = 8,
	green         = 8,
	blue          = 8,
	alpha         = 8,
	depth         = 24,
	major         = 1,
	minor         = 0,
}

// ---------------------------------------------------------------------------
// OpenGL
// ---------------------------------------------------------------------------

create_context_opengl :: proc(hints: GL_Hints = DEFAULT_GL_HINTS) -> (ctx: ^GL_Context, ok: bool) {
	h := hints
	ctx = platform_create_context_opengl(&h)
	return ctx, ctx != nil
}

destroy_context_opengl :: proc(ctx: ^GL_Context) {platform_delete_context_opengl(ctx)}

window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	return platform_window_set_context_opengl(win, ctx)
}

@(require_results)
window_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	return platform_window_get_context_opengl(win)
}

@(require_results)
window_surface_opengl :: proc(win: ^Window) -> rawptr {
	return platform_get_current_surface_opengl()
}

window_make_current_opengl :: proc(win: ^Window) {
	platform_window_make_current_context_opengl(win)
}

window_swap_buffers_opengl :: proc(win: ^Window) {platform_window_swap_buffers_opengl(win)}

@(require_results)
current_context_opengl :: proc() -> rawptr {return platform_get_current_context_opengl()}
@(require_results)
current_surface_opengl :: proc() -> rawptr {return platform_get_current_surface_opengl()}

@(require_results)
current_window_opengl :: proc() -> ^Window {
	for win := info.root; win != nil; win = win.next {
		if win.src.gl_context != nil &&
		   rawptr(win.src.gl_context.ctx) == platform_get_current_context_opengl() {
			return win
		}
	}
	return nil
}

window_set_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	platform_window_swap_interval_opengl(win, interval)
}

@(require_results)
get_proc_address_opengl :: proc(name: string) -> rawptr {
	return platform_get_proc_address_opengl(strings.clone_to_cstring(name, context.temp_allocator))
}

@(require_results)
extension_supported_opengl :: proc(ext: string) -> bool {
	return platform_extension_supported_opengl(ext)
}

@(require_results)
context_source_gl :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return rawptr(ctx.ctx)
}

// ---------------------------------------------------------------------------
// EGL
// ---------------------------------------------------------------------------

create_context_egl :: proc(hints: GL_Hints = DEFAULT_GL_HINTS) -> (ctx: ^GL_Context, ok: bool) {
	h := hints
	ctx = platform_create_context_egl(&h)
	return ctx, ctx != nil
}

destroy_context_egl :: proc(ctx: ^GL_Context) {platform_delete_context_egl(ctx)}

window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	return platform_window_set_context_egl(win, ctx)
}

@(require_results)
window_context_egl :: proc(win: ^Window) -> ^GL_Context {return platform_window_get_context_egl(
		win,
	)}

@(require_results)
window_surface_egl :: proc(win: ^Window) -> rawptr {
	ctx := win.src.gl_context
	if ctx == nil {return nil}
	return platform_egl_context_get_surface(ctx)
}

window_make_current_egl :: proc(win: ^Window) {platform_window_make_current_context_egl(win)}
window_swap_buffers_egl :: proc(win: ^Window) {platform_window_swap_buffers_egl(win)}
window_set_swap_interval_egl :: proc(
	win: ^Window,
	interval: i32,
) {platform_window_swap_interval_egl(win, interval)}

@(require_results)
display_egl :: proc() -> rawptr {return platform_get_display_egl()}
@(require_results)
current_context_egl :: proc() -> rawptr {return platform_get_current_context_egl()}
@(require_results)
current_surface_egl :: proc() -> rawptr {return platform_get_current_surface_egl()}

@(require_results)
get_proc_address_egl :: proc(name: string) -> rawptr {
	return platform_get_proc_address_egl(strings.clone_to_cstring(name, context.temp_allocator))
}

@(require_results)
extension_supported_egl :: proc(ext: string) -> bool {return platform_extension_supported_egl(ext)}

@(require_results)
context_source_egl :: proc(ctx: ^GL_Context) -> rawptr {
	return platform_egl_context_get_source_context(ctx)
}

@(require_results)
context_surface_egl :: proc(ctx: ^GL_Context) -> rawptr {
	return platform_egl_context_get_surface(ctx)
}

// ---------------------------------------------------------------------------
// Cloning
// ---------------------------------------------------------------------------

@(require_results)
clone_context_opengl :: proc(ctx: ^GL_Context) -> (clone: ^GL_Context, ok: bool) {
	if ctx == nil {return nil, false}
	clone = new(GL_Context)
	clone^ = ctx^
	when ODIN_OS == .Windows {
		if clone.kind == .WGL {
			shared := platform_clone_context_opengl(clone)
			if shared == nil {free(clone); return nil, false}
			clone^ = shared^
			free(shared)
		}
	}
	when ODIN_OS == .Linux && ODIN_PLATFORM_SUBTARGET != .Android {
		if clone.kind == .EGL {
			fixed := linux_clone_egl_context(clone)
			if fixed == nil {free(clone); return nil, false}
			clone^ = fixed^
			free(fixed)
		} else if clone.kind == .GLX {
			hints := GL_Hints{share = ctx}
			shared := x11_create_context_opengl(&hints)
			if shared == nil {free(clone); return nil, false}
			clone^ = shared^
			free(shared)
		}
	}
	return clone, true
}

@(require_results)
clone_context_egl :: proc(ctx: ^GL_Context) -> (clone: ^GL_Context, ok: bool) {
	if ctx == nil {return nil, false}
	when ODIN_OS == .Windows {
		if ctx.kind != .WGL {return nil, false}
		shared := platform_clone_context_opengl(ctx)
		if shared == nil {return nil, false}
		return shared, true
	}
	clone = new(GL_Context)
	clone^ = ctx^
	when ODIN_OS == .Linux && ODIN_PLATFORM_SUBTARGET != .Android {
		if clone.kind == .EGL {
			fixed := linux_clone_egl_context(clone)
			if fixed == nil {free(clone); return nil, false}
			clone^ = fixed^
			free(fixed)
		} else if clone.kind == .GLX {
			hints := GL_Hints{share = ctx}
			shared := x11_create_context_opengl(&hints)
			if shared == nil {free(clone); return nil, false}
			clone^ = shared^
			free(shared)
		}
	}
	return clone, true
}

@(require_results)
current_window_egl :: proc() -> ^Window {
	cur := platform_get_current_context_egl()
	if cur == nil {return nil}
	for win := info.root; win != nil; win = win.next {
		ctx := win.src.gl_context
		if ctx != nil && ctx.kind == .EGL && rawptr(ctx.egl_context) == cur {return win}
	}
	return nil
}
