// BSD (FreeBSD/OpenBSD) platform layer: X11 only.
//
// Odin's EGL bindings do not build on BSD, so EGL contexts are unavailable
// there (TODO)
#+build freebsd, openbsd

package wind

// ---------------------------------------------------------------------------
// Shared platform types
// ---------------------------------------------------------------------------

Platform_Info :: struct {
	use_wayland: bool, // always false on BSD
	class_name:  string,
	dnd_build:   bool,
	dnd_root:    ^Drop_Data,
	dnd_cur:     ^Drop_Data,
	using x11:   X11_Info,
}

Window_Src :: struct {
	using x11:  X11_Window,
	gl_context: ^GL_Context,
}

Native_Image :: struct {
	using x11: X11_Native_Image,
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
	ctx:           GLX_Context,
	egl_display:   rawptr,
	egl_config:    rawptr,
	egl_surface:   rawptr,
	egl_context:   rawptr,
	wl_egl_window: rawptr,
}

// ---------------------------------------------------------------------------
// Initialization
// ---------------------------------------------------------------------------

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	info.platform.use_wayland = false
	return x11_init(class_name, flags)
}

platform_deinit :: proc() {
	x11_deinit()
	when ODIN_OS == .FreeBSD {
		freebsd_shutdown_pollers()
	}
}

platform_init_keycodes :: proc() {init_keycodes()}

platform_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	return x11_create_window(name, flags, win)
}

platform_window_close :: proc(win: ^Window) {
	x11_window_close(win)
}

platform_window_show :: proc(win: ^Window) {
	x11_window_show(win)
}

platform_window_hide :: proc(win: ^Window) {
	x11_window_hide(win)
}

platform_window_move :: proc(win: ^Window, x, y: i32) {
	x11_window_move(win, x, y)
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	x11_window_resize(win, w, h)
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	x11_window_set_aspect_ratio(win, w, h)
}

platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	x11_window_set_min_size(win, w, h)
}

platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	x11_window_set_max_size(win, w, h)
}

platform_window_maximize :: proc(win: ^Window) {
	x11_window_maximize(win)
}

platform_window_minimize :: proc(win: ^Window) {
	x11_window_minimize(win)
}

platform_window_restore :: proc(win: ^Window) {
	x11_window_restore(win)
}

platform_window_focus :: proc(win: ^Window) {
	x11_window_focus(win)
}

platform_window_raise :: proc(win: ^Window) {
	x11_window_raise(win)
}

platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	x11_window_set_fullscreen(win, fullscreen)
}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	x11_window_set_floating(win, floating)
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	x11_window_set_opacity(win, opacity)
}

platform_window_set_border :: proc(win: ^Window, border: bool) {
	x11_window_set_border(win, border)
}

platform_window_set_title :: proc(win: ^Window, name: string) {
	x11_window_set_title(win, name)
}

platform_window_set_dnd :: proc(win: ^Window, allow: bool) {
	x11_window_set_dnd(win, allow)
}

platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	x11_window_set_mouse_passthrough(win, passthrough)
}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	return x11_window_set_icon_ex(win, data, w, h, format, type)
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	return x11_window_set_cursor(win, mouse)
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	return x11_create_cursor_standard(icon)
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	return x11_create_cursor(data, w, h, format)
}

platform_free_cursor :: proc(mouse: ^Cursor) {
	x11_free_cursor(mouse)
}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	x11_window_move_cursor(win, x, y)
}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	x11_window_set_cursor_visible(win, show)
}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {
	x11_window_flash(win, request)
}

platform_window_fetch_size :: proc(win: ^Window) {
	x11_window_fetch_size(win)
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	return x11_window_mouse(win, x, y)
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	return x11_get_global_mouse(x, y)
}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {
	x11_window_capture_mouse(win, state)
}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	x11_set_raw_mouse_mode(win, state)
}

platform_window_is_hidden :: proc(win: ^Window) -> bool {
	return x11_window_is_hidden(win)
}

platform_window_is_minimized :: proc(win: ^Window) -> bool {
	return x11_window_is_minimized(win)
}

platform_window_is_maximized :: proc(win: ^Window) -> bool {
	return x11_window_is_maximized(win)
}

platform_window_is_floating :: proc(win: ^Window) -> bool {
	return x11_window_is_floating(win)
}

platform_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	return x11_window_get_monitor(win)
}

platform_poll_events :: proc() {
	x11_poll_events()
	poll_gamepad_events()
}

platform_wait_for_event :: proc(wait_ms: i32) {
	x11_wait_for_event(wait_ms)
}

platform_stop_check_events :: proc() {
	x11_stop_check_events()
}

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	return x11_write_clipboard(data)
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	return x11_read_clipboard(requested)
}

platform_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return x11_window_create_surface_ptr(win, data, w, h, format, surface)
}

platform_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return x11_create_surface_ptr(data, w, h, format, surface)
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	x11_window_blit_surface(win, surface)
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	x11_surface_free_ptr(surface)
}

platform_poll_monitors :: proc() {
	x11_poll_monitors()
}

platform_destroy_monitors :: proc() {
	x11_destroy_monitors()
}

platform_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	return x11_monitor_workarea(mon, x, y, width, height)
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	return x11_monitor_get_modes(mon, count)
}

platform_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	return x11_monitor_get_gamma_ramp(mon, ramp)
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	return x11_monitor_set_gamma_ramp(mon, ramp)
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	return x11_monitor_set_gamma(mon, gamma)
}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	return x11_monitor_request_mode(mon, mode, request)
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	return x11_monitor_set_mode(mon, mode)
}

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	return x11_create_context_opengl(hints)
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	x11_delete_context_opengl(ctx)
}

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	return x11_window_set_context_opengl(win, ctx)
}

platform_window_make_current_context_opengl :: proc(win: ^Window) {
	x11_window_make_current_context_opengl(win)
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	x11_window_swap_buffers_opengl(win)
}

platform_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	x11_window_swap_interval_opengl(win, interval)
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	return x11_extension_supported_opengl(ext)
}

platform_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

platform_delete_context_egl :: proc(ctx: ^GL_Context) {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	if ctx != nil {free(ctx)}
}

platform_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return false
}

platform_window_make_current_context_egl :: proc(win: ^Window) {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
}

platform_window_swap_buffers_egl :: proc(win: ^Window) {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
}

platform_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
}

platform_get_current_surface_egl :: proc() -> rawptr {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

platform_extension_supported_egl :: proc(ext: string) -> bool {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return false
}

platform_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

platform_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

platform_native_format :: proc() -> Format {
	return x11_native_format()
}

platform_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	return x11_window_get_context_opengl(win)
}

platform_get_current_context_opengl :: proc() -> rawptr {
	return x11_get_current_context_opengl()
}

platform_get_current_surface_opengl :: proc() -> rawptr {
	return x11_get_current_surface_opengl()
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	return x11_get_proc_address_opengl(name)
}

platform_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

platform_get_display_egl :: proc() -> rawptr {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

platform_get_current_context_egl :: proc() -> rawptr {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

platform_get_proc_address_egl :: proc(name: cstring) -> rawptr {
	debug_report(.Warning, .X11, "EGL is not available on this platform")
	return nil
}

// TODO: evdev on openbsd?
when ODIN_OS != .FreeBSD {
platform_gamepad_count :: proc() -> int {return 0}
platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	_ = index
	return {}, false
}
}
