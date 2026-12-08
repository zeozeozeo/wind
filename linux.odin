// Linux platform layer shared by the X11 and Wayland backends.
#+build linux

package wind

import egl "vendor:egl"

when ODIN_PLATFORM_SUBTARGET != .Android {
// ---------------------------------------------------------------------------
// Shared platform types
// ---------------------------------------------------------------------------

Platform_Info :: struct {
	use_wayland: bool,
	class_name:  string,

	// Drag-and-drop state is owned by the core (wind.odin) on all backends.
	dnd_build:   bool,
	dnd_root:    ^Drop_Data,
	dnd_cur:     ^Drop_Data,
	using x11:   X11_Info,
	using wl:    Wayland_Info,
}

Window_Src :: struct {
	using x11:  X11_Window,
	using wl:   Wayland_Window,
	gl_context: ^GL_Context,
}

Native_Image :: struct {
	using x11: X11_Native_Image,
	using wl:  Wayland_Native_Image,
}

Surface :: struct {
	data:         []u8,
	w, h:         i32,
	format:       Format,
	convert_func: Image_Convert_Func,
	native:       Native_Image,
}

GL_Context_Kind :: enum u8 {
	GLX,
	EGL,
}

GL_Context :: struct {
	kind:          GL_Context_Kind,

	// GLX (X11)
	ctx:           GLX_Context,

	// EGL (X11 or Wayland)
	egl_display:   egl.Display,
	egl_config:    egl.Config,
	egl_surface:   egl.Surface,
	egl_context:   egl.Context,

	// Wayland
	wl_egl_window: rawptr,
}

// ---------------------------------------------------------------------------
// Helpers shared by both backends
// ---------------------------------------------------------------------------


// ---------------------------------------------------------------------------
// Initialization dispatch
// ---------------------------------------------------------------------------

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	info.platform.use_wayland = false
	if .X11 not_in flags {
		if wayland_init(class_name, flags) == 0 {
			info.platform.use_wayland = true
			return 0
		}
		// Wayland failed (no display, missing globals, ...): fall back to X11.
		wayland_deinit()
	}
	return x11_init(class_name, flags)
}

platform_deinit :: proc() {
	if info.platform.use_wayland {
		wayland_deinit()
	} else {
		x11_deinit()
	}
}

platform_init_keycodes :: proc() {
	// The keycode table is shared: Wayland's xkb keycodes are evdev + 8, the
	// same encoding X11 uses.
	init_keycodes()
}
// Dispatchers for the rest of the contract are generated below.

platform_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	if info.platform.use_wayland {
		return wl_create_window(name, flags, win)
	}
	return x11_create_window(name, flags, win)
}

platform_window_close :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_close(win)
		return
	}
	x11_window_close(win)
}

platform_window_show :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_show(win)
		return
	}
	x11_window_show(win)
}

platform_window_hide :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_hide(win)
		return
	}
	x11_window_hide(win)
}

platform_window_move :: proc(win: ^Window, x, y: i32) {
	if info.platform.use_wayland {
		wl_window_move(win, x, y)
		return
	}
	x11_window_move(win, x, y)
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_resize(win, w, h)
		return
	}
	x11_window_resize(win, w, h)
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_set_aspect_ratio(win, w, h)
		return
	}
	x11_window_set_aspect_ratio(win, w, h)
}

platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_set_min_size(win, w, h)
		return
	}
	x11_window_set_min_size(win, w, h)
}

platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	if info.platform.use_wayland {
		wl_window_set_max_size(win, w, h)
		return
	}
	x11_window_set_max_size(win, w, h)
}

platform_window_maximize :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_maximize(win)
		return
	}
	x11_window_maximize(win)
}

platform_window_minimize :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_minimize(win)
		return
	}
	x11_window_minimize(win)
}

platform_window_restore :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_restore(win)
		return
	}
	x11_window_restore(win)
}

platform_window_focus :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_focus(win)
		return
	}
	x11_window_focus(win)
}

platform_window_raise :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_raise(win)
		return
	}
	x11_window_raise(win)
}

platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	if info.platform.use_wayland {
		wl_window_set_fullscreen(win, fullscreen)
		return
	}
	x11_window_set_fullscreen(win, fullscreen)
}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	if info.platform.use_wayland {
		wl_window_set_floating(win, floating)
		return
	}
	x11_window_set_floating(win, floating)
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	if info.platform.use_wayland {
		wl_window_set_opacity(win, opacity)
		return
	}
	x11_window_set_opacity(win, opacity)
}

platform_window_set_border :: proc(win: ^Window, border: bool) {
	if info.platform.use_wayland {
		wl_window_set_border(win, border)
		return
	}
	x11_window_set_border(win, border)
}

platform_window_set_title :: proc(win: ^Window, name: string) {
	if info.platform.use_wayland {
		wl_window_set_title(win, name)
		return
	}
	x11_window_set_title(win, name)
}

platform_window_set_dnd :: proc(win: ^Window, allow: bool) {
	if info.platform.use_wayland {
		wl_window_set_dnd(win, allow)
		return
	}
	x11_window_set_dnd(win, allow)
}

platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	if info.platform.use_wayland {
		wl_window_set_mouse_passthrough(win, passthrough)
		return
	}
	x11_window_set_mouse_passthrough(win, passthrough)
}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_icon_ex(win, data, w, h, format, type)
	}
	return x11_window_set_icon_ex(win, data, w, h, format, type)
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_cursor(win, mouse)
	}
	return x11_window_set_cursor(win, mouse)
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	if info.platform.use_wayland {
		return wl_create_cursor_standard(icon)
	}
	return x11_create_cursor_standard(icon)
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	if info.platform.use_wayland {
		return wl_create_cursor(data, w, h, format)
	}
	return x11_create_cursor(data, w, h, format)
}

platform_free_cursor :: proc(mouse: ^Cursor) {
	if info.platform.use_wayland {
		wl_free_cursor(mouse)
		return
	}
	x11_free_cursor(mouse)
}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	if info.platform.use_wayland {
		wl_window_move_cursor(win, x, y)
		return
	}
	x11_window_move_cursor(win, x, y)
}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	if info.platform.use_wayland {
		wl_window_set_cursor_visible(win, show)
		return
	}
	x11_window_set_cursor_visible(win, show)
}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {
	if info.platform.use_wayland {
		wl_window_flash(win, request)
		return
	}
	x11_window_flash(win, request)
}

platform_window_fetch_size :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_fetch_size(win)
		return
	}
	x11_window_fetch_size(win)
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	if info.platform.use_wayland {
		return wl_window_mouse(win, x, y)
	}
	return x11_window_mouse(win, x, y)
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	if info.platform.use_wayland {
		return wl_get_global_mouse(x, y)
	}
	return x11_get_global_mouse(x, y)
}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {
	if info.platform.use_wayland {
		wl_window_capture_mouse(win, state)
		return
	}
	x11_window_capture_mouse(win, state)
}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	if info.platform.use_wayland {
		wl_set_raw_mouse_mode(win, state)
		return
	}
	x11_set_raw_mouse_mode(win, state)
}

platform_window_is_hidden :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_hidden(win)
	}
	return x11_window_is_hidden(win)
}

platform_window_is_minimized :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_minimized(win)
	}
	return x11_window_is_minimized(win)
}

platform_window_is_maximized :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_maximized(win)
	}
	return x11_window_is_maximized(win)
}

platform_window_is_floating :: proc(win: ^Window) -> bool {
	if info.platform.use_wayland {
		return wl_window_is_floating(win)
	}
	return x11_window_is_floating(win)
}

platform_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	if info.platform.use_wayland {
		return wl_window_get_monitor(win)
	}
	return x11_window_get_monitor(win)
}

platform_poll_events :: proc() {
	if info.platform.use_wayland {
		wl_poll_events()
		return
	}
	x11_poll_events()
}

platform_wait_for_event :: proc(wait_ms: i32) {
	if info.platform.use_wayland {
		wl_wait_for_event(wait_ms)
		return
	}
	x11_wait_for_event(wait_ms)
}

platform_stop_check_events :: proc() {
	if info.platform.use_wayland {
		wl_stop_check_events()
		return
	}
	x11_stop_check_events()
}

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if info.platform.use_wayland {
		return wl_write_clipboard(data)
	}
	return x11_write_clipboard(data)
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	if info.platform.use_wayland {
		return wl_read_clipboard(requested)
	}
	return x11_read_clipboard(requested)
}

platform_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if info.platform.use_wayland {
		return wl_window_create_surface_ptr(win, data, w, h, format, surface)
	}
	return x11_window_create_surface_ptr(win, data, w, h, format, surface)
}

platform_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if info.platform.use_wayland {
		return wl_create_surface_ptr(data, w, h, format, surface)
	}
	return x11_create_surface_ptr(data, w, h, format, surface)
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if info.platform.use_wayland {
		wl_window_blit_surface(win, surface)
		return
	}
	x11_window_blit_surface(win, surface)
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if info.platform.use_wayland {
		wl_surface_free_ptr(surface)
		return
	}
	x11_surface_free_ptr(surface)
}

platform_poll_monitors :: proc() {
	if info.platform.use_wayland {
		wl_poll_monitors()
		return
	}
	x11_poll_monitors()
}

platform_destroy_monitors :: proc() {
	if info.platform.use_wayland {
		wl_destroy_monitors()
		return
	}
	x11_destroy_monitors()
}

platform_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_workarea(mon, x, y, width, height)
	}
	return x11_monitor_workarea(mon, x, y, width, height)
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	if info.platform.use_wayland {
		return wl_monitor_get_modes(mon, count)
	}
	return x11_monitor_get_modes(mon, count)
}

platform_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_get_gamma_ramp(mon, ramp)
	}
	return x11_monitor_get_gamma_ramp(mon, ramp)
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_set_gamma_ramp(mon, ramp)
	}
	return x11_monitor_set_gamma_ramp(mon, ramp)
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_set_gamma(mon, gamma)
	}
	return x11_monitor_set_gamma(mon, gamma)
}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_request_mode(mon, mode, request)
	}
	return x11_monitor_request_mode(mon, mode, request)
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	if info.platform.use_wayland {
		return wl_monitor_set_mode(mon, mode)
	}
	return x11_monitor_set_mode(mon, mode)
}

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_create_context_opengl(hints)
	}
	return x11_create_context_opengl(hints)
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if info.platform.use_wayland {
		wl_delete_context_opengl(ctx)
		return
	}
	x11_delete_context_opengl(ctx)
}

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_context_opengl(win, ctx)
	}
	return x11_window_set_context_opengl(win, ctx)
}

platform_window_make_current_context_opengl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_make_current_context_opengl(win)
		return
	}
	x11_window_make_current_context_opengl(win)
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_swap_buffers_opengl(win)
		return
	}
	x11_window_swap_buffers_opengl(win)
}

platform_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	if info.platform.use_wayland {
		wl_window_swap_interval_opengl(win, interval)
		return
	}
	x11_window_swap_interval_opengl(win, interval)
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	if info.platform.use_wayland {
		return wl_extension_supported_opengl(ext)
	}
	return x11_extension_supported_opengl(ext)
}

platform_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_create_context_egl(hints)
	}
	return x11_create_context_egl(hints)
}

platform_delete_context_egl :: proc(ctx: ^GL_Context) {
	if info.platform.use_wayland {
		wl_delete_context_egl(ctx)
		return
	}
	x11_delete_context_egl(ctx)
}

platform_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if info.platform.use_wayland {
		return wl_window_set_context_egl(win, ctx)
	}
	return x11_window_set_context_egl(win, ctx)
}

platform_window_make_current_context_egl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_make_current_context_egl(win)
		return
	}
	x11_window_make_current_context_egl(win)
}

platform_window_swap_buffers_egl :: proc(win: ^Window) {
	if info.platform.use_wayland {
		wl_window_swap_buffers_egl(win)
		return
	}
	x11_window_swap_buffers_egl(win)
}

platform_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	if info.platform.use_wayland {
		wl_window_swap_interval_egl(win, interval)
		return
	}
	x11_window_swap_interval_egl(win, interval)
}

platform_get_current_surface_egl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_surface_egl()
	}
	return x11_get_current_surface_egl()
}

platform_extension_supported_egl :: proc(ext: string) -> bool {
	if info.platform.use_wayland {
		return wl_extension_supported_egl(ext)
	}
	return x11_extension_supported_egl(ext)
}

platform_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if info.platform.use_wayland {
		return wl_egl_context_get_source_context(ctx)
	}
	return x11_egl_context_get_source_context(ctx)
}

platform_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	if info.platform.use_wayland {
		return wl_egl_context_get_surface(ctx)
	}
	return x11_egl_context_get_surface(ctx)
}

platform_native_format :: proc() -> Format {
	if info.platform.use_wayland {
		return wl_native_format()
	}
	return x11_native_format()
}

platform_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_window_get_context_opengl(win)
	}
	return x11_window_get_context_opengl(win)
}

platform_get_current_context_opengl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_context_opengl()
	}
	return x11_get_current_context_opengl()
}

platform_get_current_surface_opengl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_surface_opengl()
	}
	return x11_get_current_surface_opengl()
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	if info.platform.use_wayland {
		return wl_get_proc_address_opengl(name)
	}
	return x11_get_proc_address_opengl(name)
}

platform_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {
	if info.platform.use_wayland {
		return wl_window_get_context_egl(win)
	}
	return x11_window_get_context_egl(win)
}

platform_get_display_egl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_display_egl()
	}
	return x11_get_display_egl()
}

platform_get_current_context_egl :: proc() -> rawptr {
	if info.platform.use_wayland {
		return wl_get_current_context_egl()
	}
	return x11_get_current_context_egl()
}

platform_get_proc_address_egl :: proc(name: cstring) -> rawptr {
	if info.platform.use_wayland {
		return wl_get_proc_address_egl(name)
	}
	return x11_get_proc_address_egl(name)
}
}
