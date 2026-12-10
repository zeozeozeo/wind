// EGL contexts for the Linux/X11 backend.
#+build linux

package wind

import egl "vendor:egl"

when ODIN_PLATFORM_SUBTARGET != .Android {

@(private = "file")
get_egl_display :: proc() -> egl.Display {
	p := &info.platform
	if p.egl_display != nil {return egl.Display(p.egl_display)}
	if p.display == nil {return nil}
	d := egl.GetDisplay(egl.NativeDisplayType(rawptr(p.display)))
	if d == nil {return nil}
	major, minor: i32
	if egl.Initialize(d, &major, &minor) == false {
		egl.Terminate(d)
		return nil
	}
	p.egl_display = rawptr(d)
	return d
}

x11_terminate_egl_display :: proc(p: ^Platform_Info) {
	if p.egl_display != nil {
		egl.Terminate(egl.Display(p.egl_display))
		p.egl_display = nil
	}
}

@(private = "file")
x11_egl_surface_for :: proc(ctx: ^GL_Context, win: ^Window, create: bool) -> egl.Surface {
	for e in ctx.wl_surfaces {
		if e.win == win {return e.surface}
	}
	if !create || win == nil || win.src.window == 0 {return nil}
	surf := egl.CreateWindowSurface(
		ctx.egl_display, ctx.egl_config,
		egl.NativeWindowType(uintptr(win.src.window)), nil,
	)
	if surf == nil {return nil}
	append(&ctx.wl_surfaces, Wl_Egl_Win_Surface{win = win, surface = surf})
	if ctx.egl_surface == nil {ctx.egl_surface = surf}
	return surf
}

x11_egl_detach_from :: proc(ctx: ^GL_Context, win: ^Window) {
	if ctx == nil || win == nil || ctx.kind != .EGL {return}
	for i in 0 ..< len(ctx.wl_surfaces) {
		e := ctx.wl_surfaces[i]
		if e.win != win {continue}
		if ctx.egl_display != nil && e.surface != nil {
			if egl.GetCurrentContext() == ctx.egl_context &&
			   egl.GetCurrentSurface(egl.DRAW) == e.surface {
				egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
			}
			egl.DestroySurface(ctx.egl_display, e.surface)
		}
		ordered_remove(&ctx.wl_surfaces, i)
		if ctx.egl_surface == e.surface {
			ctx.egl_surface = len(ctx.wl_surfaces) > 0 ? ctx.wl_surfaces[0].surface : nil
		}
		break
	}
}

x11_egl_detach_window :: proc(win: ^Window) {
	if win == nil {return}
	x11_egl_detach_from(win.src.gl_context, win)
}

@(private = "file")
x11_egl_destroy_surfaces :: proc(ctx: ^GL_Context) {
	if ctx.egl_display != nil {
		for e in ctx.wl_surfaces {
			if e.surface != nil {egl.DestroySurface(ctx.egl_display, e.surface)}
		}
		if len(ctx.wl_surfaces) == 0 && ctx.egl_surface != nil {
			egl.DestroySurface(ctx.egl_display, ctx.egl_surface)
		}
	}
	ctx.egl_surface = nil
	if ctx.wl_surfaces != nil {delete(ctx.wl_surfaces); ctx.wl_surfaces = nil}
}

x11_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	d := get_egl_display()
	if d == nil {return nil}
	h := hints
	if h == nil {
		d := DEFAULT_GL_HINTS
		h = &d
	}

	config_attribs := [21]i32 {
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
		egl.DEPTH_SIZE,
		h.depth,
		egl.STENCIL_SIZE,
		h.stencil,
		egl.SAMPLE_BUFFERS,
		h.samples > 0 ? 1 : 0,
		egl.SAMPLES,
		h.samples,
		egl.NONE,
	}
	config: egl.Config
	num: i32
	if egl.ChooseConfig(d, &config_attribs[0], &config, 1, &num) == false ||
	   num == 0 {return nil}

	if egl.BindAPI(egl.OPENGL_API) == false {return nil}
	share_ctx := egl.Context(nil)
	if h.share != nil && h.share.kind == .EGL {
		share_ctx = h.share.egl_context
	} else if h.share_egl != nil {
		share_ctx = egl.Context(h.share_egl)
	}
	ctx_attribs := [5]i32 {
		egl.CONTEXT_MAJOR_VERSION,
		max(h.major, 1),
		egl.CONTEXT_MINOR_VERSION,
		h.minor,
		egl.NONE,
	}
	ctx := egl.CreateContext(d, config, share_ctx, &ctx_attribs[0])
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
	x11_ctx_clear_windows(ctx)
	x11_ctx_ref_drop(ctx)
	if ctx.egl_display != nil {
		if ctx.egl_context != nil && egl.GetCurrentContext() == ctx.egl_context {
			egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
		}
	}
	x11_egl_destroy_surfaces(ctx)
	if ctx.egl_display != nil && ctx.egl_context != nil {
		egl.DestroyContext(ctx.egl_display, ctx.egl_context)
	}
	free(ctx)
}

x11_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		if win.src.gl_context != nil && win.src.gl_context.egl_display != nil {
			egl.MakeCurrent(win.src.gl_context.egl_display, nil, nil, nil)
		}
		x11_release_window_context(win)
		return true
	}
	if ctx.kind != .EGL || ctx.egl_display == nil {return false}
	if win.src.gl_context == ctx {
		surf := x11_egl_surface_for(ctx, win, false)
		if surf == nil {return false}
		return egl.MakeCurrent(ctx.egl_display, surf, surf, ctx.egl_context) != false
	}
	old := win.src.gl_context
	// A native window can back only one EGL surface at a time (Mesa
	// rejects a second), so detach the old surface first.
	if old != nil {x11_egl_detach_from(old, win)}
	surf := x11_egl_surface_for(ctx, win, true)
	if surf == nil {
		if old != nil {
			if osurf := x11_egl_surface_for(old, win, true); osurf != nil {
				egl.MakeCurrent(old.egl_display, osurf, osurf, old.egl_context)
			}
		}
		return false
	}
	if egl.MakeCurrent(ctx.egl_display, surf, surf, ctx.egl_context) == false {
		x11_egl_detach_from(ctx, win)
		if old != nil {
			if osurf := x11_egl_surface_for(old, win, true); osurf != nil {
				egl.MakeCurrent(old.egl_display, osurf, osurf, old.egl_context)
			}
		}
		return false
	}
	win.src.gl_context = ctx
	x11_ctx_ref_add(ctx)
	if old != nil {x11_release_ctx(old)}
	return true
}

x11_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {return win.src.gl_context}

x11_window_make_current_context_egl :: proc(win: ^Window) {
	if win == nil {return}
	ctx := win.src.gl_context
	if ctx == nil || ctx.kind != .EGL {return}
	surf := x11_egl_surface_for(ctx, win, false)
	if surf == nil {return}
	egl.MakeCurrent(ctx.egl_display, surf, surf, ctx.egl_context)
}

x11_window_swap_buffers_egl :: proc(win: ^Window) {
	if win == nil {return}
	ctx := win.src.gl_context
	if ctx == nil || ctx.kind != .EGL {return}
	surf := x11_egl_surface_for(ctx, win, false)
	if surf == nil {return}
	egl.SwapBuffers(ctx.egl_display, surf)
}

x11_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	ctx := win.src.gl_context
	if ctx == nil || ctx.kind != .EGL || ctx.egl_display == nil {return}
	egl.SwapInterval(ctx.egl_display, interval)
}

x11_get_display_egl :: proc() -> rawptr {return rawptr(get_egl_display())}

x11_get_current_context_egl :: proc() -> rawptr {return rawptr(egl.GetCurrentContext())}

x11_get_current_surface_egl :: proc() -> rawptr {
	d := get_egl_display()
	if d == nil {return nil}
	return rawptr(egl.GetCurrentSurface(egl.DRAW))
}

x11_get_proc_address_egl :: proc(name: cstring) -> rawptr {return egl.GetProcAddress(name)}

x11_extension_supported_egl :: proc(ext: string) -> bool {
	d := get_egl_display()
	if d == nil {return false}
	exts := egl.QueryString(d, egl.EXTENSIONS)
	if exts == nil {return false}
	return x11_extension_in_list(string(exts), ext)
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
	if ctx.egl_display == nil {
		x11_egl_destroy_surfaces(ctx)
		return
	}
	if ctx.egl_context != nil && egl.GetCurrentContext() == ctx.egl_context {
		egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
	}
	x11_egl_destroy_surfaces(ctx)
	if ctx.egl_context != nil {egl.DestroyContext(ctx.egl_display, ctx.egl_context)}
}
}
