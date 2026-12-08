// OpenGL context API (backend-provided).
package wind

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

/// Hints used when creating an OpenGL context.
GL_Hints :: struct {
	stencil:         i32,
	samples:         i32,
	stereo:          i32,
	aux_buffers:     i32,
	double_buffer:   i32,
	red:             i32,
	green:           i32,
	blue:            i32,
	alpha:           i32,
	depth:           i32,
	accum_red:       i32,
	accum_green:     i32,
	accum_blue:      i32,
	accum_alpha:     i32,
	srgb:            bool,
	robustness:      bool,
	debug:           bool,
	no_error:        bool,
	release_behavior: GL_Release_Behavior,
	profile:         GL_Profile,
	major:           i32,
	minor:           i32,
	share:           ^GL_Context,
	share_egl:       rawptr,
	renderer:        GL_Renderer,
}

@(private = "file")
global_gl_hints: GL_Hints
@(private = "file")
global_gl_hints_set: bool

default_gl_hints :: proc() -> GL_Hints {
	return {
		double_buffer = 1,
		red = 8, green = 8, blue = 8, alpha = 8,
		depth = 24,
		major = 1, minor = 0,
	}
}

set_global_hints_opengl :: proc(hints: ^GL_Hints) {
	global_gl_hints = hints^
	global_gl_hints_set = true
}

reset_global_hints_opengl :: proc() {
	global_gl_hints = {}
	global_gl_hints_set = false
}

get_global_hints_opengl :: proc() -> ^GL_Hints {
	if !global_gl_hints_set {
		global_gl_hints = default_gl_hints()
		global_gl_hints_set = true
	}
	return &global_gl_hints
}

create_context_opengl :: proc(hints: ^GL_Hints = nil) -> ^GL_Context {
	h := hints
	if h == nil { h = get_global_hints_opengl() }
	return platform_create_context_opengl(h)
}

delete_context_opengl :: proc(ctx: ^GL_Context) { platform_delete_context_opengl(ctx) }

window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	return platform_window_set_context_opengl(win, ctx)
}

window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	return platform_window_get_context_opengl(win)
}

window_get_surface_opengl :: proc(win: ^Window) -> rawptr {
	return platform_get_current_surface_opengl()
}

window_make_current_context_opengl :: proc(win: ^Window) {
	platform_window_make_current_context_opengl(win)
}

window_swap_buffers_opengl :: proc(win: ^Window) { platform_window_swap_buffers_opengl(win) }

get_current_context_opengl :: proc() -> rawptr { return platform_get_current_context_opengl() }
get_current_surface_opengl :: proc() -> rawptr { return platform_get_current_surface_opengl() }

get_current_window_opengl :: proc() -> ^Window {
	for win := info.root; win != nil; win = win.next {
		if win.src.gl_context != nil && rawptr(win.src.gl_context.ctx) == platform_get_current_context_opengl() {
			return win
		}
	}
	return nil
}

window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	platform_window_swap_interval_opengl(win, interval)
}

get_proc_address_opengl :: proc(name: string) -> Proc {
	cname := cstring(raw_data(name))
	return Proc(platform_get_proc_address_opengl(cname))
}

extension_supported_opengl :: proc(ext: string) -> bool {
	return platform_extension_supported_opengl(ext)
}

extension_supported_platform_opengl :: proc(ext: string) -> bool {
	return platform_extension_supported_opengl(ext)
}


// ---------------------------------------------------------------------------
// EGL
// ---------------------------------------------------------------------------

create_context_egl :: proc(hints: ^GL_Hints = nil) -> ^GL_Context {
	h := hints
	if h == nil { h = get_global_hints_opengl() }
	return platform_create_context_egl(h)
}

delete_context_egl :: proc(ctx: ^GL_Context) { platform_delete_context_egl(ctx) }

window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	return platform_window_set_context_egl(win, ctx)
}

window_get_context_egl :: proc(win: ^Window) -> ^GL_Context { return platform_window_get_context_egl(win) }

window_get_surface_egl :: proc(win: ^Window) -> rawptr {
	ctx := win.src.gl_context
	if ctx == nil { return nil }
	return platform_egl_context_get_surface(ctx)
}

window_make_current_context_egl :: proc(win: ^Window) { platform_window_make_current_context_egl(win) }
window_swap_buffers_egl :: proc(win: ^Window) { platform_window_swap_buffers_egl(win) }
window_swap_interval_egl :: proc(win: ^Window, interval: i32) { platform_window_swap_interval_egl(win, interval) }

get_display_egl :: proc() -> rawptr { return platform_get_display_egl() }
get_current_context_egl :: proc() -> rawptr { return platform_get_current_context_egl() }
get_current_surface_egl :: proc() -> rawptr { return platform_get_current_surface_egl() }

get_proc_address_egl :: proc(name: string) -> Proc {
	cname := cstring(raw_data(name))
	return Proc(platform_get_proc_address_egl(cname))
}

extension_supported_egl :: proc(ext: string) -> bool { return platform_extension_supported_egl(ext) }

egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	return platform_egl_context_get_source_context(ctx)
}

egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	return platform_egl_context_get_surface(ctx)
}

// ---------------------------------------------------------------------------
// Context copying
// ---------------------------------------------------------------------------

copy_context_opengl :: proc(ctx: ^GL_Context) -> ^GL_Context {
	n := wind_alloc(GL_Context)
	if !copy_context_ptr_opengl(ctx, n) { wind_free(n); return nil }
	return n
}

copy_context_ptr_opengl :: proc(ctx, new_ctx: ^GL_Context) -> bool {
	if ctx == nil || new_ctx == nil { return false }
	new_ctx^ = ctx^
	return true
}

copy_context_egl :: proc(ctx: ^GL_Context) -> ^GL_Context {
	n := wind_alloc(GL_Context)
	if !copy_context_ptr_egl(ctx, n) { wind_free(n); return nil }
	return n
}

copy_context_ptr_egl :: proc(ctx, new_ctx: ^GL_Context) -> bool {
	if ctx == nil || new_ctx == nil { return false }
	new_ctx^ = ctx^
	return true
}

gl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil { return nil }
	if ctx.kind == .EGL { return rawptr(ctx.egl_context) }
	return rawptr(ctx.ctx)
}

extension_supported_platform_egl :: proc(ext: string) -> bool { return platform_extension_supported_egl(ext) }

// ---------------------------------------------------------------------------
// Pointer variants
// ---------------------------------------------------------------------------

create_context_ptr_opengl :: proc(ctx: ^GL_Context, hints: ^GL_Hints) -> bool {
	if ctx == nil { return false }
	tmp := create_context_opengl(hints)
	if tmp == nil { return false }
	ctx^ = tmp^
	wind_free(tmp)
	return true
}

delete_context_ptr_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil { return }
	tmp := wind_alloc(GL_Context)
	tmp^ = ctx^
	ctx^ = {}
	delete_context_opengl(tmp)
}

create_context_ptr_egl :: proc(ctx: ^GL_Context, hints: ^GL_Hints) -> bool {
	if ctx == nil { return false }
	tmp := create_context_egl(hints)
	if tmp == nil { return false }
	ctx^ = tmp^
	wind_free(tmp)
	return true
}

delete_context_ptr_egl :: proc(ctx: ^GL_Context) {
	if ctx == nil { return }
	tmp := wind_alloc(GL_Context)
	tmp^ = ctx^
	ctx^ = {}
	delete_context_egl(tmp)
}

get_current_window_egl :: proc() -> ^Window {
	cur := platform_get_current_context_egl()
	if cur == nil { return nil }
	for win := info.root; win != nil; win = win.next {
		ctx := win.src.gl_context
		if ctx != nil && ctx.kind == .EGL && rawptr(ctx.egl_context) == cur { return win }
	}
	return nil
}
