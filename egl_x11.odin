// EGL contexts for the Linux/X11 backend.
#+build linux

package wind

import "core:strings"
import egl "vendor:egl"

when ODIN_PLATFORM_SUBTARGET != .Android {

@(private = "file")
get_egl_display :: proc() -> egl.Display {
	p := &info.platform
	if p.egl_display != nil {return egl.Display(p.egl_display)}
	d := egl.GetDisplay(egl.NativeDisplayType(rawptr(p.display)))
	if d == nil {return nil}
	major, minor: i32
	if egl.Initialize(d, &major, &minor) == false {return nil}
	p.egl_display = rawptr(d)
	return d
}

x11_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	d := get_egl_display()
	if d == nil {return nil}
	h := hints
	if h == nil {
		d := DEFAULT_GL_HINTS
		h = &d
	}

	config_attribs := [13]i32 {
		egl.SURFACE_TYPE,
		egl.WINDOW_BIT,
		egl.RENDERABLE_TYPE,
		egl.OPENGL_BIT,
		egl.RED_SIZE,
		h.red,
		egl.GREEN_SIZE,
		h.green,
		egl.BLUE_SIZE,
		h.blue,
		egl.ALPHA_SIZE,
		h.alpha,
		egl.NONE,
	}
	config: egl.Config
	num: i32
	if egl.ChooseConfig(d, &config_attribs[0], &config, 1, &num) == false ||
	   num == 0 {return nil}

	egl.BindAPI(egl.OPENGL_API)
	ctx_attribs := [5]i32 {
		egl.CONTEXT_MAJOR_VERSION,
		max(h.major, 1),
		egl.CONTEXT_MINOR_VERSION,
		h.minor,
		egl.NONE,
	}
	ctx := egl.CreateContext(d, config, nil, &ctx_attribs[0])
	if ctx == nil {return nil}

	out := new(GL_Context)
	out.kind = .EGL
	out.egl_display = d
	out.egl_config = config
	out.egl_context = ctx
	out.major, out.minor = max(h.major, 1), h.minor
	return out
}

x11_delete_context_egl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	if ctx.egl_surface != nil {egl.DestroySurface(ctx.egl_display, ctx.egl_surface)}
	if ctx.egl_context != nil {egl.DestroyContext(ctx.egl_display, ctx.egl_context)}
	free(ctx)
}

x11_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if ctx == nil {
		if win.src.gl_context != nil {
			egl.MakeCurrent(win.src.gl_context.egl_display, nil, nil, nil)
		}
		win.src.gl_context = nil
		return true
	}
	if ctx.egl_surface == nil {
		ctx.egl_surface = egl.CreateWindowSurface(
			ctx.egl_display,
			ctx.egl_config,
			egl.NativeWindowType(uintptr(win.src.window)),
			nil,
		)
		if ctx.egl_surface == nil {return false}
	}
	if egl.MakeCurrent(ctx.egl_display, ctx.egl_surface, ctx.egl_surface, ctx.egl_context) ==
	   false {
		return false
	}
	win.src.gl_context = ctx
	return true
}

x11_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {return win.src.gl_context}

x11_window_make_current_context_egl :: proc(win: ^Window) {
	ctx := win.src.gl_context
	if ctx == nil || ctx.kind != .EGL {return}
	egl.MakeCurrent(ctx.egl_display, ctx.egl_surface, ctx.egl_surface, ctx.egl_context)
}

x11_window_swap_buffers_egl :: proc(win: ^Window) {
	ctx := win.src.gl_context
	if ctx == nil || ctx.kind != .EGL {return}
	egl.SwapBuffers(ctx.egl_display, ctx.egl_surface)
}

x11_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	ctx := win.src.gl_context
	if ctx == nil {return}
	egl.SwapInterval(ctx.egl_display, interval)
}

x11_get_display_egl :: proc() -> rawptr {return rawptr(get_egl_display())}

x11_get_current_context_egl :: proc() -> rawptr {return rawptr(egl.GetCurrentContext())}

x11_get_current_surface_egl :: proc() -> rawptr {
	d := get_egl_display()
	if d == nil {return nil}
	return rawptr(egl.GetCurrentSurface(0x305A)) // EGL_DRAW
}

x11_get_proc_address_egl :: proc(name: cstring) -> rawptr {return egl.GetProcAddress(name)}

x11_extension_supported_egl :: proc(ext: string) -> bool {
	d := get_egl_display()
	if d == nil {return false}
	exts := egl.QueryString(d, egl.EXTENSIONS)
	if exts == nil {return false}
	return strings.contains(string(exts), ext)
}

x11_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return rawptr(ctx.egl_context)
}

x11_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return rawptr(ctx.egl_surface)
}


x11_destroy_egl_context :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
	if ctx.egl_surface != nil {egl.DestroySurface(ctx.egl_display, ctx.egl_surface)}
	if ctx.egl_context != nil {egl.DestroyContext(ctx.egl_display, ctx.egl_context)}
}
}
