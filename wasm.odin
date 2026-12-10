// WebAssembly / Emscripten browser backend.
#+build js

package wind

import "core:encoding/base64"
import "core:fmt"
import "core:strings"
import wasm_js "core:sys/wasm/js"
import "core:unicode/utf8"
import webgl "vendor:wasm/WebGL"

// ---------------------------------------------------------------------------
// Platform types
// ---------------------------------------------------------------------------

Wasm_Pen_Track :: struct {
	id:   u32,
	win:  ^Window,
	x, y: i32,
	down: bool,
}

Platform_Info :: struct {
	canvas_count:     int,
	active:           ^Window,
	focused:          ^Window,
	stop_flag:        bool,
	page_hidden:      bool,
	dnd_build:        bool,
	dnd_root:         ^Drop_Data,
	dnd_cur:          ^Drop_Data,
	owned_clipboard:  Transfer_Data,
	primary:          ^Monitor_Node,
	cursors:          [MOUSE_ICON_COUNT]string,
	hidden_cursor:    string,

	// Last pointer position seen, in client coordinates.
	mouse_x, mouse_y: i32,
	mouse_valid:      bool,
	pens:             [dynamic]Wasm_Pen_Track,

	// Currently bound WebGL context (the browser has one current context).
	gl_current:       ^GL_Context,
}

Window_Src :: struct {
	canvas:             string,
	x, y:               i32,
	w, h:               i32,
	mouse_x:            i32,
	mouse_y:            i32,
	mouse_valid:        bool,
	gl_context:         ^GL_Context,

	// Cached state used by the WebGL surface blitter.
	blit_program:       webgl.Program,
	blit_texture:       webgl.Texture,
	blit_buffer:        webgl.Buffer,
	blit_pos:           i32,
	blit_uv:            i32,
	blit_sampler:       i32,
	blit_ready:         bool,
	hidden:             bool,
	minimized:          bool,
	maximized:          bool,
	floating:           bool,
	fullscreen:         bool,
	raw_mouse:          bool,
	captured:           bool,
	dnd:                bool,
	aspect_w, aspect_h: i32,
	min_w, min_h:       i32,
	max_w, max_h:       i32,
}

Native_Image :: struct {
	buffer: [^]u8,
	w, h:   i32,
	format: Format,
}

Surface :: struct {
	data:         []u8,
	w, h:         i32,
	format:       Format,
	convert_func: Image_Convert_Func,
	native:       Native_Image,
}

GL_Context_Kind :: enum u8 {
	WebGL,
	EGL,
}

GL_Context :: struct {
	kind:        GL_Context_Kind,
	ctx:         rawptr,
	egl_context: rawptr,
	canvas:      string,
	major:       i32,
	minor:       i32,
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

@(private = "file")
eval :: proc(script: string) {
	wasm_js.evaluate(script)
}

// Escapes a UTF-8 string as a JavaScript string literal.
@(private = "file")
js_quote :: proc(s: string) -> string {
	sb: strings.Builder
	strings.builder_init(&sb)
	strings.write_byte(&sb, '"')
	for r in s {
		switch r {
		case '"':
			strings.write_string(&sb, "\\\"")
		case '\\':
			strings.write_string(&sb, "\\\\")
		case '\n':
			strings.write_string(&sb, "\\n")
		case '\r':
			strings.write_string(&sb, "\\r")
		case '\t':
			strings.write_string(&sb, "\\t")
		case '\u2028':
			strings.write_string(&sb, "\\u2028")
		case '\u2029':
			strings.write_string(&sb, "\\u2029")
		case:
			if r < 0x20 {
				fmt.sbprintf(&sb, "\\u%04x", u16(r))
			} else {
				strings.write_rune(&sb, r)
			}
		}
	}
	strings.write_byte(&sb, '"')
	return strings.to_string(sb)
}

// Creates the canvas element if it does not exist yet.
@(private = "file")
ensure_canvas :: proc(id: string) -> bool {
	if len(id) == 0 {return false}
	script := fmt.aprintf(
		"(function(){{var c=document.getElementById(%q);" +
		"if(!c){{c=document.createElement('canvas');c.id=%q;document.body.appendChild(c);}}" +
		"c.tabIndex=0;c.style.touchAction='none';" +
		"if(c.__wind_inner_w===undefined){{c.__wind_inner_w=window.innerWidth;c.__wind_inner_h=window.innerHeight;}}}})()",
		id,
		id,
	)
	defer delete(script)
	eval(script)
	return true
}

@(private = "file")
canvas_resize :: proc(id: string, w, h: i32) {
	if id == "" || w <= 0 || h <= 0 {return}
	wasm_js.set_element_key_f64(id, "width", f64(w))
	wasm_js.set_element_key_f64(id, "height", f64(h))
	wasm_js.set_element_style(id, "width", fmt.tprintf("%dpx", w))
	wasm_js.set_element_style(id, "height", fmt.tprintf("%dpx", h))
}

// Reads window.innerWidth/innerHeight. The JS bindings do not expose them, so
// the values are stashed on the canvas element and read back through the
// element property accessor.
@(private = "file")
browser_inner_size :: proc(id: string) -> (w, h: i32) {
	script := fmt.aprintf(
		"var c=document.getElementById(%q);if(c){{c.__wind_inner_w=window.innerWidth;c.__wind_inner_h=window.innerHeight;}}",
		id,
	)
	defer delete(script)
	eval(script)
	return i32(
		wasm_js.get_element_key_f64(id, "__wind_inner_w"),
	), i32(wasm_js.get_element_key_f64(id, "__wind_inner_h"))
}

@(private = "file")
screen_size :: proc() -> (w, h: i32) {
	if info != nil && info.platform.primary != nil {
		return info.platform.primary.mon.mode.w, info.platform.primary.mon.mode.h
	}
	rect := wasm_js.window_get_rect()
	return i32(rect.width), i32(rect.height)
}

@(private = "file")
focused_window :: proc() -> ^Window {
	if info == nil {return nil}
	if info.platform.focused != nil {return info.platform.focused}
	return info.root
}

@(private = "file")
add_element_event :: proc(
	win: ^Window,
	kind: wasm_js.Event_Kind,
	cb: proc(e: wasm_js.Event),
	capture := false,
) -> bool {
	return wasm_js.add_event_listener(win.src.canvas, kind, rawptr(win), cb, capture)
}

@(private = "file")
remove_element_event :: proc(
	win: ^Window,
	kind: wasm_js.Event_Kind,
	cb: proc(e: wasm_js.Event),
	capture := false,
) {
	wasm_js.remove_event_listener(win.src.canvas, kind, rawptr(win), cb, capture)
}

// Installs a small JS helper on the canvas so that drop payloads (which the
// Odin DOM bindings do not expose) can be read back through element
// properties. The helper is registered before the Odin listeners, so it runs
// first for the same event.
@(private = "file")
setup_drop :: proc(id: string) {
	script := fmt.aprintf(
		"(function(){{var c=document.getElementById(%q);if(!c)return;" +
		"c.__wind_drop_text='';c.__wind_drop_files='';" +
		"c.__wind_drag_over=function(e){{e.preventDefault();}};" +
		"c.__wind_drop=function(e){{e.preventDefault();var t='';var f='';" +
		"if(e.dataTransfer){{try{{t=e.dataTransfer.getData('text/plain')||'';}}catch(_){{}}" +
		"try{{var n=[];for(var i=0;i<e.dataTransfer.files.length;i++)n.push(e.dataTransfer.files[i].name);" +
		"f=n.join('\\n');}}catch(_){{}}}}" +
		"c.__wind_drop_text=t;c.__wind_drop_files=f;}};" +
		"c.addEventListener('dragover',c.__wind_drag_over,true);" +
		"c.addEventListener('drop',c.__wind_drop,true);}})()",
		id,
	)
	defer delete(script)
	eval(script)
}

@(private = "file")
teardown_drop :: proc(id: string) {
	script := fmt.aprintf(
		"var c=document.getElementById(%q);if(c){{" +
		"c.removeEventListener('dragover',c.__wind_drag_over,true);" +
		"c.removeEventListener('drop',c.__wind_drop,true);}}",
		id,
	)
	defer delete(script)
	eval(script)
}

// ---------------------------------------------------------------------------
// Keycodes (DOM KeyboardEvent.code strings)
// ---------------------------------------------------------------------------

@(private = "file")
key_table := [?]struct {
	code: string,
	key:  Key,
} {
	{"Escape", .Escape},
	{"Backquote", .Backtick},
	{"Digit0", .Num_0},
	{"Digit1", .Num_1},
	{"Digit2", .Num_2},
	{"Digit3", .Num_3},
	{"Digit4", .Num_4},
	{"Digit5", .Num_5},
	{"Digit6", .Num_6},
	{"Digit7", .Num_7},
	{"Digit8", .Num_8},
	{"Digit9", .Num_9},
	{"Minus", .Minus},
	{"Equal", .Equal},
	{"Backspace", .BackSpace},
	{"Tab", .Tab},
	{"KeyA", .A},
	{"KeyB", .B},
	{"KeyC", .C},
	{"KeyD", .D},
	{"KeyE", .E},
	{"KeyF", .F},
	{"KeyG", .G},
	{"KeyH", .H},
	{"KeyI", .I},
	{"KeyJ", .J},
	{"KeyK", .K},
	{"KeyL", .L},
	{"KeyM", .M},
	{"KeyN", .N},
	{"KeyO", .O},
	{"KeyP", .P},
	{"KeyQ", .Q},
	{"KeyR", .R},
	{"KeyS", .S},
	{"KeyT", .T},
	{"KeyU", .U},
	{"KeyV", .V},
	{"KeyW", .W},
	{"KeyX", .X},
	{"KeyY", .Y},
	{"KeyZ", .Z},
	{"BracketLeft", .Bracket},
	{"BracketRight", .CloseBracket},
	{"Enter", .Return},
	{"ControlLeft", .ControlL},
	{"ControlRight", .ControlR},
	{"Semicolon", .Semicolon},
	{"Quote", .Apostrophe},
	{"ShiftLeft", .ShiftL},
	{"ShiftRight", .ShiftR},
	{"Backslash", .BackSlash},
	{"Comma", .Comma},
	{"Period", .Period},
	{"Slash", .Slash},
	{"AltLeft", .AltL},
	{"AltRight", .AltR},
	{"Space", .Space},
	{"CapsLock", .CapsLock},
	{"F1", .F1},
	{"F2", .F2},
	{"F3", .F3},
	{"F4", .F4},
	{"F5", .F5},
	{"F6", .F6},
	{"F7", .F7},
	{"F8", .F8},
	{"F9", .F9},
	{"F10", .F10},
	{"F11", .F11},
	{"F12", .F12},
	{"F13", .F13},
	{"F14", .F14},
	{"F15", .F15},
	{"F16", .F16},
	{"F17", .F17},
	{"F18", .F18},
	{"F19", .F19},
	{"F20", .F20},
	{"F21", .F21},
	{"F22", .F22},
	{"F23", .F23},
	{"F24", .F24},
	{"NumpadMultiply", .PadMultiply},
	{"NumpadAdd", .PadPlus},
	{"NumpadSubtract", .PadMinus},
	{"NumpadDivide", .PadSlash},
	{"NumpadEnter", .PadReturn},
	{"NumpadEqual", .PadEqual},
	{"NumpadDecimal", .PadPeriod},
	{"Numpad0", .Pad0},
	{"Numpad1", .Pad1},
	{"Numpad2", .Pad2},
	{"Numpad3", .Pad3},
	{"Numpad4", .Pad4},
	{"Numpad5", .Pad5},
	{"Numpad6", .Pad6},
	{"Numpad7", .Pad7},
	{"Numpad8", .Pad8},
	{"Numpad9", .Pad9},
	{"NumLock", .NumLock},
	{"ArrowUp", .Up},
	{"ArrowDown", .Down},
	{"ArrowLeft", .Left},
	{"ArrowRight", .Right},
	{"Insert", .Insert},
	{"Delete", .Delete},
	{"Home", .Home},
	{"End", .End},
	{"PageUp", .PageUp},
	{"PageDown", .PageDown},
	{"MetaLeft", .SuperL},
	{"MetaRight", .SuperR},
	{"OSLeft", .SuperL},
	{"OSRight", .SuperR},
	{"ContextMenu", .Menu},
	{"ScrollLock", .ScrollLock},
	{"PrintScreen", .PrintScreen},
	{"Pause", .Pause},
	{"IntlBackslash", .World1},
	{"IntlRo", .World2},
}

@(private = "file")
key_index :: proc(code: string) -> int {
	for entry, i in key_table {
		if entry.code == code {return i}
	}
	return -1
}

@(private = "file")
key_from_string :: proc(s: string) -> Key {
	if len(s) == 0 {return .None}
	r, _ := utf8.decode_rune(s)
	switch {
	case r >= 'a' && r <= 'z':
		return Key(r)
	case r >= 'A' && r <= 'Z':
		return Key(r - 'A' + 'a')
	case r >= '0' && r <= '9':
		return Key(r)
	}
	switch r {
	case ' ':
		return .Space
	case '.':
		return .Period
	case ',':
		return .Comma
	case '/':
		return .Slash
	case '[':
		return .Bracket
	case ']':
		return .CloseBracket
	case ';':
		return .Semicolon
	case '\'':
		return .Apostrophe
	case '\\':
		return .BackSlash
	case '-':
		return .Minus
	case '=':
		return .Equal
	case '`':
		return .Backtick
	case '\n':
		return .Return
	case '\t':
		return .Tab
	case '\b':
		return .BackSpace
	}
	return .None
}

@(private = "file")
event_key :: proc(e: wasm_js.Event) -> Key {
	i := key_index(e.key.code)
	if i >= 0 && i < 256 {
		k := info.keycodes[i]
		if k != .None {return k}
	}
	return key_from_string(e.key.key)
}

platform_init_keycodes :: proc() {
	for i in 0 ..< 256 {info.keycodes[i] = .None}
	for entry, i in key_table {
		if i < 256 {info.keycodes[i] = entry.key}
	}

	for i in int(Key.Space) ..< int(Key.Count) {
		for y in 0 ..< 256 {
			if info.keycodes[y] == Key(i) {
				info.api_keycodes[i] = u32(y)
				break
			}
		}
	}
	reset_key()
}

// ---------------------------------------------------------------------------
// Init / deinit
// ---------------------------------------------------------------------------

@(private = "file")
register_global_events :: proc() {
	wasm_js.add_window_event_listener(.Key_Down, nil, on_key_down, true)
	wasm_js.add_window_event_listener(.Key_Up, nil, on_key_up, true)
	wasm_js.add_window_event_listener(.Resize, nil, on_resize)
	wasm_js.add_document_event_listener(.Visibility_Change, nil, on_visibility)
	wasm_js.add_document_event_listener(.Fullscreen_Change, nil, on_fullscreen)
}

@(private = "file")
unregister_global_events :: proc() {
	wasm_js.remove_window_event_listener(.Key_Down, nil, on_key_down, true)
	wasm_js.remove_window_event_listener(.Key_Up, nil, on_key_up, true)
	wasm_js.remove_window_event_listener(.Resize, nil, on_resize)
	wasm_js.remove_document_event_listener(.Visibility_Change, nil, on_visibility)
	wasm_js.remove_document_event_listener(.Fullscreen_Change, nil, on_fullscreen)
}

platform_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	p := &info.platform
	_ = class_name
	_ = flags

	p.cursors = {
		"default",
		"default",
		"text",
		"crosshair",
		"pointer",
		"ew-resize",
		"ns-resize",
		"nwse-resize",
		"nesw-resize",
		"nw-resize",
		"n-resize",
		"ne-resize",
		"e-resize",
		"se-resize",
		"s-resize",
		"sw-resize",
		"w-resize",
		"move",
		"not-allowed",
		"wait",
		"progress",
	}
	p.hidden_cursor = "none"
	p.canvas_count = 0

	if !ensure_canvas("canvas") {
		return -1
	}

	register_global_events()
	return 0
}

platform_deinit :: proc() {
	p := &info.platform

	unregister_global_events()

	for win := info.root; win != nil; win = win.next {
		unregister_window_events(win)
		teardown_drop(win.src.canvas)
	}

	destroy_transfer_data(p.owned_clipboard)
	p.owned_clipboard = {}
	node := p.dnd_root
	for node != nil {
		next := node.next
		free(node)
		node = next
	}
	p.dnd_root = nil
	p.dnd_cur = nil
	p.active = nil
	p.focused = nil
	p.gl_current = nil
	p.mouse_valid = false
	pen_tracks := p.pens
	p.pens = nil
	pen_cancel_tracks(pen_tracks[:])
	if pen_tracks != nil {delete(pen_tracks)}
	p.canvas_count = 0
	p.stop_flag = false
	p.page_hidden = false
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

@(private = "file")
register_window_events :: proc(win: ^Window) {
	add_element_event(win, .Pointer_Move, on_pointer_move)
	add_element_event(win, .Pointer_Down, on_pointer_down)
	add_element_event(win, .Pointer_Up, on_pointer_up)
	add_element_event(win, .Pointer_Enter, on_pointer_enter)
	add_element_event(win, .Pointer_Leave, on_pointer_leave)
	add_element_event(win, .Pointer_Cancel, on_pointer_cancel)
	wasm_js.add_custom_event_listener(win.src.canvas, "pointerout", rawptr(win), on_pointer_out)
	add_element_event(win, .Wheel, on_wheel)
	add_element_event(win, .Focus, on_focus)
	add_element_event(win, .Blur, on_blur)

	wasm_js.add_custom_event_listener(win.src.canvas, "dragenter", rawptr(win), on_drag_enter)
	wasm_js.add_custom_event_listener(win.src.canvas, "dragover", rawptr(win), on_drag_over)
	wasm_js.add_custom_event_listener(win.src.canvas, "dragleave", rawptr(win), on_drag_leave)
	wasm_js.add_custom_event_listener(win.src.canvas, "drop", rawptr(win), on_drop)
}

@(private = "file")
unregister_window_events :: proc(win: ^Window) {
	if win == nil || len(win.src.canvas) == 0 {return}

	remove_element_event(win, .Pointer_Move, on_pointer_move)
	remove_element_event(win, .Pointer_Down, on_pointer_down)
	remove_element_event(win, .Pointer_Up, on_pointer_up)
	remove_element_event(win, .Pointer_Enter, on_pointer_enter)
	remove_element_event(win, .Pointer_Leave, on_pointer_leave)
	remove_element_event(win, .Pointer_Cancel, on_pointer_cancel)
	wasm_js.remove_custom_event_listener(win.src.canvas, "pointerout", rawptr(win), on_pointer_out)
	remove_element_event(win, .Wheel, on_wheel)
	remove_element_event(win, .Focus, on_focus)
	remove_element_event(win, .Blur, on_blur)

	wasm_js.remove_custom_event_listener(win.src.canvas, "dragenter", rawptr(win), on_drag_enter)
	wasm_js.remove_custom_event_listener(win.src.canvas, "dragover", rawptr(win), on_drag_over)
	wasm_js.remove_custom_event_listener(win.src.canvas, "dragleave", rawptr(win), on_drag_leave)
	wasm_js.remove_custom_event_listener(win.src.canvas, "drop", rawptr(win), on_drop)
}

platform_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	p := &info.platform
	p.active = win
	index := p.canvas_count
	p.canvas_count += 1

	id := index == 0 ? strings.clone("canvas") : fmt.aprintf("wind-canvas-%d", index)
	if !ensure_canvas(id) {
		delete(id)
		return nil
	}

	win.src.canvas = id
	win.src.x, win.src.y = win.x, win.y
	win.src.w, win.src.h = win.w, win.h
	win.src.hidden = .Hide in flags
	win.src.dnd = .Allow_DND in flags

	canvas_resize(id, win.w, win.h)
	wasm_js.set_document_title(name)

	setup_drop(id)
	register_window_events(win)

	if p.primary != nil {
		win.internal.monitor = &p.primary.mon
	}
	return win
}

platform_window_close :: proc(win: ^Window) {
	if win == nil {return}

	pen_tracks: [dynamic]Wasm_Pen_Track
	for i := 0; i < len(info.platform.pens); {
		if info.platform.pens[i].win == win {
			append(&pen_tracks, info.platform.pens[i])
			ordered_remove(&info.platform.pens, i)
		} else {
			i += 1
		}
	}
	pen_cancel_tracks(pen_tracks[:])
	if pen_tracks != nil {delete(pen_tracks)}
	if !wasm_window_alive(win) {return}

	unregister_window_events(win)
	teardown_drop(win.src.canvas)

	if win.src.gl_context != nil {
		if win.src.blit_ready && webgl.SetCurrentContextById(win.src.canvas) {
			if win.src.blit_buffer != 0 {webgl.DeleteBuffer(win.src.blit_buffer)}
			if win.src.blit_texture != 0 {webgl.DeleteTexture(win.src.blit_texture)}
			if win.src.blit_program != 0 {webgl.DeleteProgram(win.src.blit_program)}
			win.src.blit_ready = false
		}
		platform_delete_context_opengl(win.src.gl_context)
		win.src.gl_context = nil
	}

	if info.platform.focused == win {info.platform.focused = nil}
	if info.platform.active == win {info.platform.active = nil}
	if len(win.src.canvas) > 0 {
		delete(win.src.canvas)
		win.src.canvas = ""
	}
}

platform_window_show :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = false
	wasm_js.set_element_style(win.src.canvas, "display", "block")
}

platform_window_hide :: proc(win: ^Window) {
	if win == nil {return}
	win.src.hidden = true
	wasm_js.set_element_style(win.src.canvas, "display", "none")
}

// The browser window cannot be moved; the logical position is kept by the core.
platform_window_move :: proc(win: ^Window, x, y: i32) {
	win.src.x, win.src.y = x, y
}

platform_window_resize :: proc(win: ^Window, w, h: i32) {
	if win == nil {return}

	ww, hh := w, h
	if win.src.min_w > 0 {ww = max(ww, win.src.min_w)}
	if win.src.min_h > 0 {hh = max(hh, win.src.min_h)}
	if win.src.max_w > 0 {ww = min(ww, win.src.max_w)}
	if win.src.max_h > 0 {hh = min(hh, win.src.max_h)}
	ww, hh = max(ww, 1), max(hh, 1)

	canvas_resize(win.src.canvas, ww, hh)
	win.src.w, win.src.h = ww, hh
	window_resized_callback(win, ww, hh)
}

platform_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	win.src.aspect_w, win.src.aspect_h = w, h
}

platform_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	win.src.min_w, win.src.min_h = w, h
}

platform_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	win.src.max_w, win.src.max_h = w, h
}

platform_window_maximize :: proc(win: ^Window) {
	if win == nil || win.src.maximized {return}
	win.src.maximized = true
	w, h := screen_size()
	platform_window_resize(win, w, h)
	window_maximized_callback(win, win.x, win.y, win.w, win.h)
}

platform_window_minimize :: proc(win: ^Window) {
	if win == nil || win.src.maximized {return}
	win.src.minimized = true
	win.internal.old_x, win.internal.old_y = win.x, win.y
	win.internal.old_w, win.internal.old_h = win.w, win.h
	window_minimized_callback(win)
}

platform_window_restore :: proc(win: ^Window) {
	if win == nil {return}
	was_restorable := win.src.maximized || win.src.minimized
	was_max := win.src.maximized
	win.src.maximized = false
	win.src.minimized = false
	if was_max && win.internal.old_w > 0 && win.internal.old_h > 0 {
		platform_window_resize(win, win.internal.old_w, win.internal.old_h)
	}
	if was_restorable {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
}

platform_window_focus :: proc(win: ^Window) {
	if win == nil {return}
	script := fmt.aprintf(
		"var c=document.getElementById(%q);if(c&&c.focus)c.focus();",
		win.src.canvas,
	)
	defer delete(script)
	eval(script)
}

platform_window_raise :: proc(win: ^Window) {
	// Browsers do not allow a page to raise or reorder its own window.
}

platform_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	if fullscreen {
		eval(
			"var d=document.documentElement;" +
			"if(d.requestFullscreen){var p=d.requestFullscreen();if(p&&p.catch)p.catch(function(){});}" +
			"else if(d.webkitRequestFullscreen)d.webkitRequestFullscreen();",
		)
	} else {
		eval(
			"if(document.exitFullscreen){var p=document.exitFullscreen();if(p&&p.catch)p.catch(function(){});}" +
			"else if(document.webkitExitFullscreen)document.webkitExitFullscreen();",
		)
	}
}

platform_window_set_floating :: proc(win: ^Window, floating: bool) {
	win.src.floating = floating
}

platform_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	if win == nil {return}
	wasm_js.set_element_style(win.src.canvas, "opacity", fmt.tprintf("%f", f32(opacity) / 255.0))
}

platform_window_set_border :: proc(win: ^Window, border: bool) {
	// A canvas has no window decorations to toggle.
}

platform_window_set_title :: proc(win: ^Window, name: string) {
	wasm_js.set_document_title(name)
}

platform_window_set_dnd :: proc(win: ^Window, allow: bool) {
	if win == nil {return}
	win.src.dnd = allow
}

platform_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	if win == nil {return}
	wasm_js.set_element_style(win.src.canvas, "pointerEvents", passthrough ? "none" : "auto")
}

platform_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	// Setting the favicon needs a DOM <link> element, which the bindings do
	// not expose.
	return false
}

platform_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if win == nil || mouse == nil {return false}
	index := int(mouse^) - 1
	if index < 0 || index >= MOUSE_ICON_COUNT {return false}
	wasm_js.set_element_style(win.src.canvas, "cursor", info.platform.cursors[index])
	return true
}

platform_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	i := icon
	if i == .Count {i = .Normal}
	m := new(Cursor)
	m^ = Cursor(uintptr(u8(i)) + 1)
	return m
}

platform_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	// Custom cursor images would need a data-URL encoded PNG.
	return nil
}

platform_free_cursor :: proc(mouse: ^Cursor) {}

platform_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	// Browsers forbid warping the pointer; only pointer lock is available.
}

platform_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	if win == nil {return}
	wasm_js.set_element_style(
		win.src.canvas,
		"cursor",
		show ? info.platform.cursors[u8(Cursor_Shape.Normal)] : info.platform.hidden_cursor,
	)
}

platform_window_flash :: proc(win: ^Window, request: Flash_Request) {
	// There is no taskbar flashing in the browser.
}

platform_window_fetch_size :: proc(win: ^Window) {
	if win == nil {return}
	w := i32(wasm_js.get_element_key_f64(win.src.canvas, "width"))
	h := i32(wasm_js.get_element_key_f64(win.src.canvas, "height"))
	if w > 0 {win.w = w; win.src.w = w}
	if h > 0 {win.h = h; win.src.h = h}
}

platform_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	if win == nil || !win.src.mouse_valid {return false}
	if x != nil {x^ = win.src.mouse_x}
	if y != nil {y^ = win.src.mouse_y}
	return true
}

platform_get_global_mouse :: proc(x, y: ^i32) -> bool {
	if info == nil || !info.platform.mouse_valid {return false}
	if x != nil {x^ = info.platform.mouse_x}
	if y != nil {y^ = info.platform.mouse_y}
	return true
}

platform_window_capture_mouse :: proc(win: ^Window, state: bool) {
	if win == nil {return}
	win.src.captured = state
	if state {
		script := fmt.aprintf(
			"var c=document.getElementById(%q);if(c&&c.requestPointerLock){var p=c.requestPointerLock();if(p&&p.catch)p.catch(function(){});}",
			win.src.canvas,
		)
		defer delete(script)
		eval(script)
	} else {
		eval("if(document.exitPointerLock)document.exitPointerLock();")
	}
}

platform_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	if win == nil {return}
	// Browsers always deliver delta (movementX/Y) through pointer events; the
	// flag only selects which callback the backend feeds.
	win.src.raw_mouse = state
}

platform_window_is_hidden :: proc(win: ^Window) -> bool {
	return win != nil && win.src.hidden
}

platform_window_is_minimized :: proc(win: ^Window) -> bool {
	return win != nil && win.src.minimized
}

platform_window_is_maximized :: proc(win: ^Window) -> bool {
	return win != nil && win.src.maximized
}

platform_window_is_floating :: proc(win: ^Window) -> bool {
	return win != nil && win.src.floating
}

platform_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	if info != nil && info.platform.primary != nil {
		return &info.platform.primary.mon
	}
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

platform_poll_events :: proc() {
	// DOM events are delivered asynchronously by the browser between frames;
	// there is no native queue to drain here.
	reset_prev_state()
	wasm_refresh_gamepads()
	poll_gamepad_events()
}

platform_wait_for_event :: proc(wait_ms: i32) {
	// The browser main thread cannot block. Events arrive through the DOM
	// callbacks while the application returns to the event loop.
	_ = wait_ms
}

platform_stop_check_events :: proc() {
	info.platform.stop_flag = true
}

@(private = "file")
update_mods :: proc(win: ^Window, ctrl, shift, alt, meta: bool) {
	win.internal.mod = {}
	if ctrl {win.internal.mod += {.Control}}
	if shift {win.internal.mod += {.Shift}}
	if alt {win.internal.mod += {.Alt}}
	if meta {win.internal.mod += {.Super}}
}

@(private = "file")
on_key_down :: proc(e: wasm_js.Event) {
	win := focused_window()
	if win == nil {return}

	update_mods(win, e.key.ctrl, e.key.shift, e.key.alt, e.key.meta)
	if len(e.key.key) == 1 {
		r, _ := utf8.decode_rune(e.key.key)
		key_char_callback(win, u32(r))
	}
	key_callback(win, event_key(e), win.internal.mod, e.key.repeat, true)
}

@(private = "file")
on_key_up :: proc(e: wasm_js.Event) {
	win := focused_window()
	if win == nil {return}

	update_mods(win, e.key.ctrl, e.key.shift, e.key.alt, e.key.meta)
	key_callback(win, event_key(e), win.internal.mod, false, false)
}

@(private = "file")
pointer_pos :: proc(e: wasm_js.Event) -> (x, y: i32) {
	return i32(e.mouse.offset[0]), i32(e.mouse.offset[1])
}

@(private = "file")
track_pointer :: proc(win: ^Window, e: wasm_js.Event) {
	x, y := pointer_pos(e)
	win.src.mouse_x, win.src.mouse_y = x, y
	win.src.mouse_valid = true
	info.platform.mouse_x = i32(e.mouse.client[0])
	info.platform.mouse_y = i32(e.mouse.client[1])
	info.platform.mouse_valid = true
}

@(private = "file")
is_pen_pointer :: proc(e: wasm_js.Event) -> bool {
	return e.mouse.pointer.pointer_type == .Pen
}

@(private = "file")
pen_id :: proc(e: wasm_js.Event) -> u32 {
	return u32(i32(e.mouse.pointer.pointer_id))
}

@(private = "file")
pen_find :: proc(win: ^Window, id: u32) -> int {
	for t, i in info.platform.pens {
		if t.win == win && t.id == id {return i}
	}
	return -1
}

@(private = "file")
wasm_window_alive :: proc(win: ^Window) -> bool {
	if win == nil || info == nil {return false}
	for w := info.root; w != nil; w = w.next {
		if w == win {return true}
	}
	return false
}

@(private = "file")
pen_cancel_tracks :: proc(tracks: []Wasm_Pen_Track) {
	for t in tracks {
		if !wasm_window_alive(t.win) {continue}
		if t.down {
			pen_callback(t.win, t.id, t.x, t.y, 0, 0, 0, 0, .Pen, false, .Cancel)
			if !wasm_window_alive(t.win) {continue}
		}
		pen_callback(t.win, t.id, t.x, t.y, 0, 0, 0, 0, .Pen, false, .Proximity_Out)
	}
}

@(private = "file")
pen_ensure :: proc(win: ^Window, id: u32, x, y: i32) -> (idx: int, fresh: bool) {
	idx = pen_find(win, id)
	if idx >= 0 {
		info.platform.pens[idx].x = x
		info.platform.pens[idx].y = y
		return idx, false
	}
	append(&info.platform.pens, Wasm_Pen_Track{id = id, win = win, x = x, y = y})
	return len(info.platform.pens) - 1, true
}

@(private = "file")
pen_emit :: proc(
	win: ^Window,
	e: wasm_js.Event,
	x, y: i32,
	pressure: f32,
	down: bool,
	action: Pen_Action,
) {
	rotation := f32(e.mouse.pointer.twist)
	if rotation != rotation {rotation = 0}
	for rotation < 0 {rotation += 360}
	for rotation >= 360 {rotation -= 360}
	pen_callback(
		win,
		pen_id(e),
		x,
		y,
		pressure,
		clamp(f32(e.mouse.pointer.tilt[0]), -90, 90),
		clamp(f32(e.mouse.pointer.tilt[1]), -90, 90),
		rotation,
		.Pen,
		down,
		action,
	)
}

@(private = "file")
pen_pressure :: proc(e: wasm_js.Event) -> f32 {
	return clamp(f32(e.mouse.pointer.pressure), 0, 1)
}

@(private = "file")
pen_down_state :: proc(e: wasm_js.Event) -> bool {
	return (0 in e.mouse.buttons) || pen_pressure(e) > 0
}

@(private = "file")
pen_on_enter :: proc(win: ^Window, e: wasm_js.Event) {
	x, y := pointer_pos(e)
	_, fresh := pen_ensure(win, pen_id(e), x, y)
	if !fresh {return}
	pen_emit(win, e, x, y, 0, false, .Proximity_In)
}

@(private = "file")
pen_on_move :: proc(win: ^Window, e: wasm_js.Event) {
	x, y := pointer_pos(e)
	pressure := pen_pressure(e)
	idx, fresh := pen_ensure(win, pen_id(e), x, y)
	if fresh {pen_emit(win, e, x, y, 0, false, .Proximity_In)}
	idx = pen_find(win, pen_id(e))
	if idx < 0 {return}
	down := pen_down_state(e)
	info.platform.pens[idx].down = down
	pen_emit(win, e, x, y, pressure, down, .Move)
}

@(private = "file")
pen_on_down :: proc(win: ^Window, e: wasm_js.Event) {
	x, y := pointer_pos(e)
	pressure := pen_pressure(e)
	idx, fresh := pen_ensure(win, pen_id(e), x, y)
	if fresh {pen_emit(win, e, x, y, 0, false, .Proximity_In)}
	idx = pen_find(win, pen_id(e))
	if idx < 0 {return}
	if info.platform.pens[idx].down {
		pen_emit(win, e, x, y, pressure, true, .Move)
		return
	}
	info.platform.pens[idx].down = true
	pen_emit(win, e, x, y, pressure, true, .Down)
}

@(private = "file")
pen_on_up :: proc(win: ^Window, e: wasm_js.Event) {
	idx := pen_find(win, pen_id(e))
	if idx < 0 {return}
	x, y := pointer_pos(e)
	info.platform.pens[idx].x = x
	info.platform.pens[idx].y = y
	info.platform.pens[idx].down = false
	pen_emit(win, e, x, y, 0, false, .Up)
}

@(private = "file")
pen_on_leave :: proc(win: ^Window, e: wasm_js.Event) {
	idx := pen_find(win, pen_id(e))
	if idx < 0 {return}
	t := info.platform.pens[idx]
	ordered_remove(&info.platform.pens, idx)
	if t.down {
		pen_emit(win, e, t.x, t.y, 0, false, .Cancel)
		if !wasm_window_alive(win) {return}
	}
	pen_emit(win, e, t.x, t.y, 0, false, .Proximity_Out)
}

@(private = "file")
pen_on_cancel :: proc(win: ^Window, e: wasm_js.Event) {
	idx := pen_find(win, pen_id(e))
	if idx < 0 {return}
	t := info.platform.pens[idx]
	ordered_remove(&info.platform.pens, idx)
	pen_emit(win, e, t.x, t.y, 0, false, .Cancel)
	if !wasm_window_alive(win) {return}
	pen_emit(win, e, t.x, t.y, 0, false, .Proximity_Out)
}

@(private = "file")
on_pointer_move :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	track_pointer(win, e)
	if is_pen_pointer(e) {pen_on_move(win, e)}
	if !wasm_window_alive(win) {return}

	mouse_motion_callback(win, win.src.mouse_x, win.src.mouse_y)
	if !wasm_window_alive(win) {return}
	if win.internal.raw_mouse || win.internal.capture_mouse {
		raw_motion_callback(win, f32(e.mouse.movement[0]), f32(e.mouse.movement[1]))
	}
}

@(private = "file")
mouse_button :: proc(button: i16) -> Mouse_Button {
	switch button {
	case 0:
		return .Left
	case 1:
		return .Middle
	case 2:
		return .Right
	case 3:
		return .Misc1
	case 4:
		return .Misc2
	}
	return .Count
}

@(private = "file")
on_pointer_down :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	track_pointer(win, e)
	if is_pen_pointer(e) {pen_on_down(win, e)}
	if !wasm_window_alive(win) {return}
	b := mouse_button(e.mouse.button)
	if b != .Count {mouse_button_callback(win, b, true)}
}

@(private = "file")
on_pointer_up :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	track_pointer(win, e)
	if is_pen_pointer(e) {pen_on_up(win, e)}
	if !wasm_window_alive(win) {return}
	b := mouse_button(e.mouse.button)
	if b != .Count {mouse_button_callback(win, b, false)}
}

@(private = "file")
on_pointer_enter :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	x, y := pointer_pos(e)
	win.src.mouse_x, win.src.mouse_y = x, y
	win.src.mouse_valid = true
	if is_pen_pointer(e) {pen_on_enter(win, e)}
	if !wasm_window_alive(win) {return}
	mouse_notify_callback(win, x, y, true)
}

@(private = "file")
on_pointer_leave :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	if is_pen_pointer(e) {pen_on_leave(win, e)}
	if !wasm_window_alive(win) {return}
	mouse_notify_callback(win, win.src.mouse_x, win.src.mouse_y, false)
}

@(private = "file")
on_pointer_out :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	if is_pen_pointer(e) {pen_on_leave(win, e)}
}

@(private = "file")
on_pointer_cancel :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	if is_pen_pointer(e) {pen_on_cancel(win, e)}
	if !wasm_window_alive(win) {return}
	for b in Mouse_Button {
		if b == .Count {continue}
		if !wasm_window_alive(win) {return}
		if is_mouse_down(b) {mouse_button_callback(win, b, false)}
	}
}

@(private = "file")
on_wheel :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}

	dx := f32(e.wheel.delta[0])
	dy := f32(e.wheel.delta[1])
	#partial switch e.wheel.delta_mode {
	case .Line:
		dx *= 16
		dy *= 16
	case .Page:
		dx *= 100
		dy *= 100
	}
	// wind reports positive values when scrolling up.
	mouse_scroll_callback(win, -dx, -dy)
	wasm_js.event_prevent_default()
}

@(private = "file")
on_focus :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	info.platform.focused = win
	window_focus_callback(win, true)
}

@(private = "file")
on_blur :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	if info.platform.focused == win {info.platform.focused = nil}
	window_focus_callback(win, false)
}

@(private = "file")
on_resize :: proc(e: wasm_js.Event) {
	if info == nil || info.root == nil {return}
	win := info.root
	w, h := browser_inner_size(win.src.canvas)
	if w <= 0 || h <= 0 {return}
	canvas_resize(win.src.canvas, w, h)
	win.src.w, win.src.h = w, h
	window_resized_callback(win, w, h)
}

@(private = "file")
on_visibility :: proc(e: wasm_js.Event) {
	if info == nil || info.root == nil {return}
	win := info.root
	if e.visibility_change.is_visible {
		info.platform.page_hidden = false
		if .Minimize in win.internal.flags {
			window_restored_callback(win, win.x, win.y, win.w, win.h)
		}
	} else {
		info.platform.page_hidden = true
		window_minimized_callback(win)
	}
}

@(private = "file")
on_fullscreen :: proc(e: wasm_js.Event) {
	if info == nil || info.root == nil {return}
	win := info.root

	if !win.src.fullscreen {
		win.internal.old_x, win.internal.old_y = win.x, win.y
		win.internal.old_w, win.internal.old_h = win.w, win.h
		win.src.fullscreen = true
		w, h := screen_size()
		canvas_resize(win.src.canvas, w, h)
		window_resized_callback(win, w, h)
	} else {
		win.src.fullscreen = false
		w := max(win.internal.old_w > 0 ? win.internal.old_w : win.w, 1)
		h := max(win.internal.old_h > 0 ? win.internal.old_h : win.h, 1)
		canvas_resize(win.src.canvas, w, h)
		window_resized_callback(win, w, h)
	}
}

@(private = "file")
on_drag_enter :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	x, y := pointer_pos(e)
	data_drag_callback(win, .Unknown, .Enter, x, y)
}

@(private = "file")
on_drag_over :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	wasm_js.event_prevent_default()
	x, y := pointer_pos(e)
	mouse_motion_callback(win, x, y)
	data_drag_callback(win, .Unknown, .Move, x, y)
}

@(private = "file")
on_drag_leave :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	x, y := pointer_pos(e)
	data_drag_callback(win, .Unknown, .Exit, x, y)
}

@(private = "file")
on_drop :: proc(e: wasm_js.Event) {
	win := (^Window)(e.user_data)
	if win == nil {return}
	wasm_js.event_prevent_default()

	buf: [8192]u8
	text := wasm_js.get_element_key_string(win.src.canvas, "__wind_drop_text", buf[:])
	if len(text) > 0 {
		data_drop_callback(win, cstring(&buf[0]), uint(len(text)), .Text)
	}

	files := wasm_js.get_element_key_string(win.src.canvas, "__wind_drop_files", buf[:])
	if len(files) > 0 {
		for line in strings.split_lines(files, context.temp_allocator) {
			if len(line) == 0 {continue}
			out := make([]u8, len(line) + 1, context.temp_allocator)
			for j in 0 ..< len(line) {out[j] = line[j]}
			out[len(line)] = 0
			data_drop_callback(win, cstring(&out[0]), uint(len(line) + 1), .File)
		}
	}
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

platform_write_clipboard :: proc(data: Transfer_Data) -> bool {
	if data.type != .Text {return false}

	p := &info.platform
	destroy_transfer_data(p.owned_clipboard)
	p.owned_clipboard = clone_transfer_data(data)

	text := string(p.owned_clipboard.data)
	quoted := js_quote(text)
	defer delete(quoted)
	script := fmt.aprintf(
		"if(navigator.clipboard&&navigator.clipboard.writeText){var p=navigator.clipboard.writeText(%s);if(p&&p.catch)p.catch(function(){});}",
		quoted,
	)
	defer delete(script)
	eval(script)
	return true
}

platform_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	if requested != .Text {return {}, false}

	p := &info.platform
	if len(p.owned_clipboard.data) > 0 {
		return clone_transfer_data(p.owned_clipboard), true
	}

	id := ""
	if info.root != nil {id = info.root.src.canvas}
	if len(id) == 0 {return {}, false}

	// navigator.clipboard.readText is asynchronous: a previous call caches its
	// result on the canvas element, which is returned here on the next poll.
	n := wasm_js.get_element_key_string_length(id, "__wind_clipboard")
	if n > 0 {
		cached := make([]u8, n + 1, context.temp_allocator)
		text := wasm_js.get_element_key_string(id, "__wind_clipboard", cached)
		out := Transfer_Data {
			type = .Text,
			data = make([]u8, len(text)),
		}
		for i in 0 ..< len(text) {out.data[i] = u8(text[i])}
		return out, true
	}

	script := fmt.aprintf(
		"if(navigator.clipboard&&navigator.clipboard.readText){" +
		"navigator.clipboard.readText().then(function(t){" +
		"var c=document.getElementById(%q);if(c)c.__wind_clipboard=t;}).catch(function(){});}",
		id,
	)
	defer delete(script)
	eval(script)
	return {}, false
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

platform_native_format :: proc() -> Format {return .RGBA8}

@(private = "file")
surface_create :: proc(data: []u8, w, h: i32, format: Format, surface: ^Surface) -> bool {
	if data == nil || w <= 0 || h <= 0 {return false}
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format

	surface.native.w, surface.native.h = w, h
	surface.native.format = .RGBA8
	surface.native.buffer = _alloc_bytes(uint(w * h * 4))
	return surface.native.buffer != nil
}

platform_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return surface_create(data, w, h, format, surface)
}

platform_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return surface_create(data, w, h, format, surface)
}

platform_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if win == nil || surface == nil || surface.native.buffer == nil {return}

	if win.src.gl_context != nil {
		blit_surface_webgl(win, surface)
	} else {
		blit_surface_2d(win, surface)
	}
}

@(private = "file")
blit_surface_2d :: proc(win: ^Window, surface: ^Surface) {
	size := int(surface.w * surface.h * 4)
	copy_image_data(
		surface.native.buffer[:size],
		surface.w,
		surface.h,
		.RGBA8,
		surface.data,
		surface.format,
		surface.convert_func,
	)
	encoded, err := base64.encode(surface.native.buffer[:size])
	if err != .None {return}
	defer delete(encoded)

	script := fmt.aprintf(
		"var c=document.getElementById(%q);var x=c&&c.getContext('2d');" +
		"if(x){var b=atob(%q);var i=x.createImageData(%d,%d);" +
		"for(var j=0;j<i.data.length;j++)i.data[j]=b.charCodeAt(j);" +
		"x.putImageData(i,0,0);}",
		win.src.canvas,
		encoded,
		surface.w,
		surface.h,
	)
	defer delete(script)
	eval(script)
}

@(private = "file")
blit_surface_webgl :: proc(win: ^Window, surface: ^Surface) {
	if !webgl.SetCurrentContextById(win.src.canvas) {return}

	p := &win.src
	if !p.blit_ready {
		program, ok := webgl.CreateProgramFromStrings(
			[]string {
				`attribute vec2 a_pos;
attribute vec2 a_uv;
varying vec2 v_uv;
void main() {
	v_uv = a_uv;
	gl_Position = vec4(a_pos, 0.0, 1.0);
}`,
			},
			[]string {
				`precision mediump float;
varying vec2 v_uv;
uniform sampler2D u_tex;
void main() {
	gl_FragColor = texture2D(u_tex, v_uv);
}`,
			},
		)
		if !ok {return}
		p.blit_program = program
		p.blit_pos = webgl.GetAttribLocation(program, "a_pos")
		p.blit_uv = webgl.GetAttribLocation(program, "a_uv")
		p.blit_sampler = webgl.GetUniformLocation(program, "u_tex")
		p.blit_buffer = webgl.CreateBuffer()
		p.blit_texture = webgl.CreateTexture()
		p.blit_ready = true
	}

	copy_image_data(
		surface.native.buffer[:int(surface.w * surface.h * 4)],
		surface.w,
		surface.h,
		.RGBA8,
		surface.data,
		surface.format,
		surface.convert_func,
	)

	w := min(win.w, surface.w)
	h := min(win.h, surface.h)
	if w <= 0 || h <= 0 {return}

	x0 := f32(-1)
	y0 := f32(-1)
	x1 := x0 + 2 * f32(w) / f32(max(win.w, 1))
	y1 := y0 + 2 * f32(h) / f32(max(win.h, 1))

	// Sample only the visible top-left part of the surface (1:1 pixels).
	u1 := f32(w) / f32(surface.w)
	v1 := f32(h) / f32(surface.h)

	// Interleaved position (clip space) and UV. The texture's first row is at
	// v = 0, which is the top of the surface, so flip v relative to the quad.
	vertices := [16]f32{x0, y1, 0, 0, x1, y1, u1, 0, x0, y0, 0, v1, x1, y0, u1, v1}

	webgl.UseProgram(p.blit_program)
	webgl.ActiveTexture(webgl.TEXTURE0)
	webgl.BindTexture(webgl.TEXTURE_2D, p.blit_texture)
	webgl.TexParameteri(webgl.TEXTURE_2D, webgl.TEXTURE_MIN_FILTER, i32(webgl.NEAREST))
	webgl.TexParameteri(webgl.TEXTURE_2D, webgl.TEXTURE_MAG_FILTER, i32(webgl.NEAREST))
	webgl.TexParameteri(webgl.TEXTURE_2D, webgl.TEXTURE_WRAP_S, i32(webgl.CLAMP_TO_EDGE))
	webgl.TexParameteri(webgl.TEXTURE_2D, webgl.TEXTURE_WRAP_T, i32(webgl.CLAMP_TO_EDGE))
	webgl.TexImage2D(
		webgl.TEXTURE_2D,
		0,
		webgl.RGBA,
		surface.w,
		surface.h,
		0,
		webgl.RGBA,
		webgl.UNSIGNED_BYTE,
		int(surface.w * surface.h * 4),
		rawptr(surface.native.buffer),
	)
	webgl.Uniform1i(p.blit_sampler, 0)

	webgl.BindBuffer(webgl.ARRAY_BUFFER, p.blit_buffer)
	webgl.BufferData(
		webgl.ARRAY_BUFFER,
		size_of(vertices),
		rawptr(&vertices[0]),
		webgl.STATIC_DRAW,
	)

	webgl.EnableVertexAttribArray(p.blit_pos)
	webgl.VertexAttribPointer(p.blit_pos, 2, webgl.FLOAT, false, size_of(f32) * 4, uintptr(0))
	webgl.EnableVertexAttribArray(p.blit_uv)
	webgl.VertexAttribPointer(
		p.blit_uv,
		2,
		webgl.FLOAT,
		false,
		size_of(f32) * 4,
		uintptr(size_of(f32) * 2),
	)

	webgl.Enable(webgl.BLEND)
	webgl.BlendFunc(webgl.SRC_ALPHA, webgl.ONE_MINUS_SRC_ALPHA)
	webgl.DrawArrays(webgl.TRIANGLE_STRIP, 0, 4)

	webgl.DisableVertexAttribArray(p.blit_pos)
	webgl.DisableVertexAttribArray(p.blit_uv)
}

platform_surface_free_ptr :: proc(surface: ^Surface) {
	if surface == nil {return}
	if surface.native.buffer != nil {
		free(surface.native.buffer)
		surface.native.buffer = nil
	}
	surface.data = nil
	surface.w, surface.h = 0, 0
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

platform_poll_monitors :: proc() {
	p := &info.platform

	if p.primary == nil {
		node := new(Monitor_Node)
		node.next = info.monitors.list.head
		info.monitors.list.head = node
		info.monitors.list.cur = node
		info.monitors.count += 1
		p.primary = node
		info.monitors.primary = node
	}

	node := p.primary
	node.disconnected = false
	node.platform_id = 1

	rect := wasm_js.window_get_rect()
	ratio := f32(wasm_js.device_pixel_ratio())
	if ratio <= 0 {ratio = 1}

	m := &node.mon
	m.node = node
	m.x, m.y = 0, 0
	m.mode.w, m.mode.h = i32(rect.width), i32(rect.height)
	m.mode.refresh_rate = 0
	m.mode.red, m.mode.green, m.mode.blue = 8, 8, 8
	m.scale_x, m.scale_y = ratio, ratio
	m.pixel_ratio = ratio
	m.phys_w = f32(m.mode.w) * ratio
	m.phys_h = f32(m.mode.h) * ratio

	name := "Browser"
	n := min(len(name), len(m.name) - 1)
	for i in 0 ..< n {m.name[i] = name[i]}
	m.name[n] = 0
}

platform_destroy_monitors :: proc() {
	node := info.monitors.list.head
	for node != nil {
		next := node.next
		if node.modes != nil {delete(node.modes[:node.mode_count])}
		free(node)
		node = next
	}
	info.monitors = {}
	info.platform.primary = nil
}

platform_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if mon == nil {return false}
	// The viewport is the visible workarea in a browser.
	if x != nil {x^ = mon.x}
	if y != nil {y^ = mon.y}
	if width != nil {width^ = mon.mode.w}
	if height != nil {height^ = mon.mode.h}
	return true
}

platform_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	count^ = 0
	if mon == nil {return nil}
	modes := make([]Monitor_Mode, 1)
	modes[0] = mon.mode
	count^ = 1
	return raw_data(modes)
}

platform_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	// The browser does not expose display gamma.
	return false
}

platform_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	return false
}

platform_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {
	return false
}

platform_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	// Display modes cannot be changed from a web page.
	return false
}

platform_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {
	return false
}

// ---------------------------------------------------------------------------
// WebGL
// ---------------------------------------------------------------------------

platform_create_context_opengl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	h := hints
	if h == nil {
		d := DEFAULT_GL_HINTS
		h = &d
	}

	id := "canvas"
	if info != nil && info.platform.active != nil && len(info.platform.active.src.canvas) > 0 {
		id = info.platform.active.src.canvas
	}
	if !ensure_canvas(id) {return nil}

	attrs: webgl.ContextAttributes
	if h.alpha == 0 {attrs += {.disableAlpha}}
	if h.depth == 0 {attrs += {.disableDepth}}
	if h.stencil > 0 {attrs += {.stencil}}
	if h.samples <= 0 {attrs += {.disableAntialias}}

	if !webgl.CreateCurrentContextById(id, attrs) {
		debug_report(.Error, .OpenGL, "failed to create a WebGL context")
		return nil
	}

	ctx := new(GL_Context)
	ctx.ctx = rawptr(ctx)
	ctx.egl_context = rawptr(ctx)
	ctx.canvas = strings.clone(id)
	webgl.GetWebGLVersion(&ctx.major, &ctx.minor)
	ctx.kind = .WebGL

	info.platform.gl_current = ctx
	return ctx
}

platform_delete_context_opengl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	if info != nil && info.platform.gl_current == ctx {
		info.platform.gl_current = nil
	}
	if len(ctx.canvas) > 0 {delete(ctx.canvas)}
	free(ctx)
}

platform_window_set_context_opengl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		win.src.gl_context = nil
		return true
	}
	if len(ctx.canvas) > 0 && ctx.canvas != win.src.canvas {
		debug_report(.Warning, .OpenGL, "WebGL context belongs to a different canvas")
		return false
	}
	if !webgl.SetCurrentContextById(win.src.canvas) {return false}
	win.src.gl_context = ctx
	info.platform.gl_current = ctx
	return true
}

platform_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {
	return win.src.gl_context
}

platform_window_make_current_context_opengl :: proc(win: ^Window) {
	if win == nil || win.src.gl_context == nil {return}
	if webgl.SetCurrentContextById(win.src.canvas) {
		info.platform.gl_current = win.src.gl_context
	}
}

platform_window_swap_buffers_opengl :: proc(win: ^Window) {
	// The browser presents the canvas automatically at the end of the frame.
}

platform_get_current_context_opengl :: proc() -> rawptr {
	if info == nil || info.platform.gl_current == nil {return nil}
	return rawptr(info.platform.gl_current)
}

platform_get_current_surface_opengl :: proc() -> rawptr {
	return platform_get_current_context_opengl()
}

platform_window_swap_interval_opengl :: proc(win: ^Window, interval: i32) {
	// vsync is controlled by the browser.
}

platform_get_proc_address_opengl :: proc(name: cstring) -> rawptr {
	// WebGL entry points are statically bound through vendor:wasm/WebGL;
	// there is no dynamic loader in the browser.
	return nil
}

platform_extension_supported_opengl :: proc(ext: string) -> bool {
	if info == nil || info.platform.gl_current == nil {return false}
	return webgl.IsExtensionSupported(ext)
}

// EGL does not exist in the browser; the WebGL context fills the same role.

platform_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	ctx := platform_create_context_opengl(hints)
	if ctx != nil {ctx.kind = .EGL}
	return ctx
}

platform_delete_context_egl :: proc(ctx: ^GL_Context) {
	platform_delete_context_opengl(ctx)
}

platform_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	return platform_window_set_context_opengl(win, ctx)
}

platform_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {
	return win.src.gl_context
}

platform_window_make_current_context_egl :: proc(win: ^Window) {
	platform_window_make_current_context_opengl(win)
}

platform_window_swap_buffers_egl :: proc(win: ^Window) {
	platform_window_swap_buffers_opengl(win)
}

platform_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	platform_window_swap_interval_opengl(win, interval)
}

platform_get_display_egl :: proc() -> rawptr {return nil}

platform_get_current_context_egl :: proc() -> rawptr {
	return platform_get_current_context_opengl()
}

platform_get_current_surface_egl :: proc() -> rawptr {
	return platform_get_current_surface_opengl()
}

platform_get_proc_address_egl :: proc(name: cstring) -> rawptr {
	return platform_get_proc_address_opengl(name)
}

platform_extension_supported_egl :: proc(ext: string) -> bool {
	return platform_extension_supported_opengl(ext)
}

platform_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return ctx.ctx
}

platform_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return ctx.ctx
}
// ---------------------------------------------------------------------------
// Native accessors (nothing native to hand out in the browser)
// ---------------------------------------------------------------------------

is_wayland :: proc() -> bool {return false}

display_x11 :: proc() -> rawptr {return nil}
display_wayland :: proc() -> rawptr {return nil}
layer_osx :: proc() -> rawptr {return nil}
macos_move_to_resource_dir :: proc() {}

window_x11 :: proc(win: ^Window) -> u64 {return 0}
window_hwnd :: proc(win: ^Window) -> rawptr {return nil}
window_hdc :: proc(win: ^Window) -> rawptr {return nil}
window_view_osx :: proc(win: ^Window) -> rawptr {return nil}
window_set_layer_osx :: proc(win: ^Window, layer: rawptr) {}
window_wayland :: proc(win: ^Window) -> rawptr {return nil}


key_map_phys :: proc(key: Key) -> Key {return key}

// Gamepads (navigator.getGamepads()).
@(private = "file")
wasm_gamepads: [16]Gamepad_State
@(private = "file")
wasm_gamepad_raw_index: [16]int
@(private = "file")
wasm_gamepad_count_cached: int
@(private = "file")
wasm_gamepads_primed: bool

@(private = "file")
wasm_refresh_gamepads :: proc() {
	wasm_gamepads_primed = true
	wasm_gamepad_raw_index = {}
	n := 0
	button_map := [17]Gamepad_Button {
		.A,
		.B,
		.X,
		.Y,
		.Left_Shoulder,
		.Right_Shoulder,
		.Count, // 6: left trigger (analog value below)
		.Count, // 7: right trigger
		.Back,
		.Start,
		.Left_Thumb,
		.Right_Thumb,
		.DPad_Up,
		.DPad_Down,
		.DPad_Left,
		.DPad_Right,
		.Guide,
	}
	for i in 0 ..< 16 {
		js_state: wasm_js.Gamepad_State
		if !wasm_js.get_gamepad_state(i, &js_state) || !js_state.connected {continue}
		st: Gamepad_State
		st.connected = true
		for bi in 0 ..< min(js_state.button_count, 17) {
			btn := &js_state.buttons[bi]
			if bi == 6 {
				st.left_trigger = clamp(f32(btn.value), 0, 1)
			} else if bi == 7 {
				st.right_trigger = clamp(f32(btn.value), 0, 1)
			} else if btn.pressed && button_map[bi] != .Count {
				st.buttons += {button_map[bi]}
			}
		}
		if js_state.axis_count > 0 {st.left_x = f32(js_state.axes[0])}
		if js_state.axis_count > 1 {st.left_y = f32(js_state.axes[1])}
		if js_state.axis_count > 2 {st.right_x = f32(js_state.axes[2])}
		if js_state.axis_count > 3 {st.right_y = f32(js_state.axes[3])}
		wasm_gamepads[n] = st
		wasm_gamepad_raw_index[n] = js_state.index
		n += 1
	}
	wasm_gamepad_count_cached = n
}

platform_gamepad_count :: proc() -> int {
	if !wasm_gamepads_primed {wasm_refresh_gamepads()}
	return wasm_gamepad_count_cached
}

platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	if !wasm_gamepads_primed {wasm_refresh_gamepads()}
	if index < 0 || index >= wasm_gamepad_count_cached {return {}, false}
	return wasm_gamepads[index], true
}

@(private = "file")
wasm_gamepad_vibrate_js :: proc(index: int, action: string) -> bool {
	if info == nil || info.root == nil {return false}
	if !wasm_gamepads_primed {wasm_refresh_gamepads()}
	if index < 0 || index >= wasm_gamepad_count_cached {return false}
	canvas := info.root.src.canvas
	script := fmt.tprintf(
		"(function(){{var c=document.getElementById(%s);if(!c){{return;}}" +
		"var gp=navigator.getGamepads()[%d];" +
		"var a=gp&&gp.vibrationActuator;" +
		"var ok=!!(a&&a.effects&&a.effects.indexOf('dual-rumble')>=0);" +
		"c.__wind_vib_ok=ok?1:0;if(!ok){{return;}}%s}})();",
		js_quote(canvas),
		wasm_gamepad_raw_index[index],
		action,
	)
	eval(script)
	return wasm_js.get_element_key_f64(canvas, "__wind_vib_ok") != 0
}

platform_gamepad_supports_vibration :: proc(index: int) -> bool {
	return wasm_gamepad_vibrate_js(index, "")
}

platform_gamepad_set_vibration :: proc(index: int, low, high: f32, duration_ms: u32) -> bool {
	action := fmt.tprintf(
		"var p=a.playEffect('dual-rumble',{{startDelay:0,duration:%d,weakMagnitude:%f,strongMagnitude:%f}});" +
		"if(p&&p.catch){{p.catch(function(){{}});}}",
		duration_ms,
		clamp(high, 0, 1),
		clamp(low, 0, 1),
	)
	return wasm_gamepad_vibrate_js(index, action)
}

platform_gamepad_stop_vibration :: proc(index: int) -> bool {
	return wasm_gamepad_vibrate_js(
		index,
		"if(a.reset){var p=a.reset();if(p&&p.catch){p.catch(function(){});}}",
	)
}

@(private = "file")
wasm_device_vibrate_js :: proc(duration_ms: u32) -> bool {
	if info == nil || info.root == nil {return false}
	canvas := info.root.src.canvas
	eval(
		fmt.tprintf(
			"(function(){{var c=document.getElementById(%s);if(!c){{return;}}" +
			"c.__wind_vib_ok=(('vibrate' in navigator)&&navigator.vibrate(%d))?1:0;}})();",
			js_quote(canvas),
			duration_ms,
		),
	)
	return wasm_js.get_element_key_f64(canvas, "__wind_vib_ok") != 0
}

platform_vibrate :: proc(duration_ms: u32, strength: f32) -> bool {
	_ = strength // navigator.vibrate has no strength parameter
	return wasm_device_vibrate_js(duration_ms)
}

platform_stop_vibration :: proc() -> bool {
	return wasm_device_vibrate_js(0)
}
