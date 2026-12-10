// Linux/Wayland backend.
#+build linux

package wind

import "base:runtime"
import "core:c"
import "core:dynlib"
import "core:fmt"
import "core:strings"
import "core:sys/linux"
import "core:sys/posix"
import "core:unicode/utf8"
import egl "vendor:egl"

WL_ADVANCED_SMOOTH_RESIZE :: #config(ADVANCED_SMOOTH_RESIZE, true)

when ODIN_PLATFORM_SUBTARGET != .Android {
// ---------------------------------------------------------------------------
// libwayland-client ABI
// ---------------------------------------------------------------------------

foreign import wl_client "system:wayland-client"
foreign import wl_egl "system:wayland-egl"

Wl_Proxy :: struct {}
Wl_Display :: struct {}
Wl_Registry :: struct {}
Wl_Compositor :: struct {}
Wl_Surface :: struct {}
Wl_Region :: struct {}
Wl_Shm :: struct {}
Wl_Shm_Pool :: struct {}
Wl_Buffer :: struct {}
Wl_Seat :: struct {}
Wl_Pointer :: struct {}
Wl_Keyboard :: struct {}
Wl_Output :: struct {}
Wl_Callback :: struct {}
Wl_Touch :: struct {}
Zwp_Tablet_Manager_V2 :: struct {}
Zwp_Tablet_Seat_V2 :: struct {}
Zwp_Tablet_V2 :: struct {}
Zwp_Tablet_Tool_V2 :: struct {}
Zwp_Tablet_Pad_V2 :: struct {}
Zwp_Tablet_Pad_Group_V2 :: struct {}
Zwp_Tablet_Pad_Ring_V2 :: struct {}
Zwp_Tablet_Pad_Strip_V2 :: struct {}
Zwp_Tablet_Pad_Dial_V2 :: struct {}
Wp_Fractional_Scale_Manager_V1 :: struct {}
Wp_Fractional_Scale_V1 :: struct {}
Wl_Data_Device_Manager :: struct {}
Wl_Data_Device :: struct {}
Wl_Data_Offer :: struct {}
Wl_Data_Source :: struct {}
Xdg_Wm_Base :: struct {}
Xdg_Surface :: struct {}
Xdg_Toplevel :: struct {}
Zxdg_Decoration_Manager :: struct {}
Zxdg_Toplevel_Decoration :: struct {}
Zwp_Pointer_Constraints_V1 :: struct {}
Zwp_Locked_Pointer_V1 :: struct {}
Zwp_Relative_Pointer_Manager_V1 :: struct {}
Zwp_Relative_Pointer_V1 :: struct {}
Wp_Pointer_Warp_V1 :: struct {}
Xdg_Activation_V1 :: struct {}
Xdg_Activation_Token_V1 :: struct {}
Xdg_Toplevel_Icon_Manager_V1 :: struct {}
Xdg_Toplevel_Icon_V1 :: struct {}
Zxdg_Output_Manager_V1 :: struct {}
Zxdg_Output_V1 :: struct {}
Wl_Cursor_Theme :: struct {}
Wl_Cursor :: struct {}
Wl_Cursor_Image :: struct {}
Libdecor :: struct {}
Libdecor_Frame :: struct {}
Libdecor_Configuration :: struct {}
Libdecor_State :: struct {}

Wl_Array :: struct {
	size:  uint,
	alloc: uint,
	data:  rawptr,
}

Wl_Interface :: struct {
	name:         cstring,
	version:      i32,
	method_count: i32,
	methods:      [^]Wl_Message,
	event_count:  i32,
	events:       [^]Wl_Message,
}

Wl_Message :: struct {
	name:      cstring,
	signature: cstring,
	types:     [^]^Wl_Interface,
}

@(default_calling_convention = "c")
foreign wl_client {
	wl_display_connect :: proc(name: cstring) -> ^Wl_Display ---
	wl_display_disconnect :: proc(display: ^Wl_Display) ---
	wl_display_dispatch_pending :: proc(display: ^Wl_Display) -> i32 ---
	wl_display_flush :: proc(display: ^Wl_Display) -> i32 ---
	wl_display_roundtrip :: proc(display: ^Wl_Display) -> i32 ---
	wl_display_prepare_read :: proc(display: ^Wl_Display) -> i32 ---
	wl_display_read_events :: proc(display: ^Wl_Display) -> i32 ---
	wl_display_cancel_read :: proc(display: ^Wl_Display) ---
	wl_display_get_fd :: proc(display: ^Wl_Display) -> i32 ---
	wl_display_get_error :: proc(display: ^Wl_Display) -> i32 ---
	wl_display_get_protocol_error :: proc(display: ^Wl_Display, iface: ^^Wl_Interface, id: ^u32) -> u32 ---
	wl_proxy_marshal_flags :: proc(proxy: ^Wl_Proxy, opcode: u32, interface: ^Wl_Interface, version: u32, flags: u32, #c_vararg args: ..any) -> ^Wl_Proxy ---
	wl_proxy_add_listener :: proc(proxy: ^Wl_Proxy, listener: rawptr, data: rawptr) -> i32 ---
	wl_proxy_get_version :: proc(proxy: ^Wl_Proxy) -> u32 ---
	wl_proxy_destroy :: proc(proxy: ^Wl_Proxy) ---

	wl_display_interface: Wl_Interface
	wl_registry_interface: Wl_Interface
	wl_compositor_interface: Wl_Interface
	wl_surface_interface: Wl_Interface
	wl_region_interface: Wl_Interface
	wl_shm_interface: Wl_Interface
	wl_shm_pool_interface: Wl_Interface
	wl_buffer_interface: Wl_Interface
	wl_seat_interface: Wl_Interface
	wl_pointer_interface: Wl_Interface
	wl_keyboard_interface: Wl_Interface
	wl_touch_interface: Wl_Interface
	wl_output_interface: Wl_Interface
	wl_callback_interface: Wl_Interface
	wl_data_device_manager_interface: Wl_Interface
	wl_data_device_interface: Wl_Interface
	wl_data_offer_interface: Wl_Interface
	wl_data_source_interface: Wl_Interface
}

@(default_calling_convention = "c")
foreign wl_egl {
	wl_egl_window_create :: proc(surface: ^Wl_Surface, width, height: i32) -> rawptr ---
	wl_egl_window_destroy :: proc(egl_window: rawptr) ---
	wl_egl_window_resize :: proc(egl_window: rawptr, width, height: i32, dx, dy: i32) ---
}

// ---------------------------------------------------------------------------
// xkbcommon ABI
// ---------------------------------------------------------------------------

Xkb_Context :: struct {}
Xkb_Keymap :: struct {}
Xkb_State :: struct {}

XKB_CONTEXT_NO_FLAGS :: i32(0)
XKB_KEYMAP_FORMAT_TEXT_V1 :: i32(1)
XKB_KEYMAP_COMPILE_NO_FLAGS :: i32(0)
XKB_STATE_MODS_EFFECTIVE :: i32(1)

xkb_context_new: proc "c" (flags: i32) -> ^Xkb_Context
xkb_context_unref: proc "c" (ctx: ^Xkb_Context)
xkb_keymap_new_from_string: proc "c" (
	ctx: ^Xkb_Context,
	str: cstring,
	format: i32,
	flags: i32,
) -> ^Xkb_Keymap
xkb_keymap_unref: proc "c" (keymap: ^Xkb_Keymap)
xkb_state_new: proc "c" (keymap: ^Xkb_Keymap) -> ^Xkb_State
xkb_state_unref: proc "c" (state: ^Xkb_State)
xkb_state_update_mask: proc "c" (
	state: ^Xkb_State,
	depressed_mods, latched_mods, locked_mods, depressed_layout, latched_layout, locked_layout: u32,
) -> i32
xkb_state_key_get_utf8: proc "c" (state: ^Xkb_State, key: u32, buffer: cstring, size: uint) -> i32
xkb_state_mod_name_is_active: proc "c" (state: ^Xkb_State, name: cstring, type: i32) -> i32

wl_cursor_theme_load: proc "c" (name: cstring, size: i32, shm: ^Wl_Shm) -> ^Wl_Cursor_Theme
wl_cursor_theme_destroy: proc "c" (theme: ^Wl_Cursor_Theme)
wl_cursor_theme_get_cursor: proc "c" (theme: ^Wl_Cursor_Theme, name: cstring) -> ^Wl_Cursor
wl_cursor_image_get_buffer: proc "c" (image: ^Wl_Cursor_Image) -> ^Wl_Buffer

wl_optional_loaded: bool
wl_xkb_lib: dynlib.Library
wl_cursor_lib_handle: dynlib.Library

@(private = "file")
wl_dyn_sym :: proc(lib: dynlib.Library, name: string, $T: typeid) -> T {
	ptr, found := dynlib.symbol_address(lib, name)
	if !found || ptr == nil {return nil}
	return transmute(T)ptr
}

@(private = "file")
wl_load_optional_libs :: proc() {
	if wl_optional_loaded {return}
	wl_optional_loaded = true
	if lib, ok := dynlib.load_library("libxkbcommon.so.0"); ok {
		wl_xkb_lib = lib
		xkb_context_new = wl_dyn_sym(lib, "xkb_context_new", type_of(xkb_context_new))
		xkb_context_unref = wl_dyn_sym(lib, "xkb_context_unref", type_of(xkb_context_unref))
		xkb_keymap_new_from_string = wl_dyn_sym(
			lib,
			"xkb_keymap_new_from_string",
			type_of(xkb_keymap_new_from_string),
		)
		xkb_keymap_unref = wl_dyn_sym(lib, "xkb_keymap_unref", type_of(xkb_keymap_unref))
		xkb_state_new = wl_dyn_sym(lib, "xkb_state_new", type_of(xkb_state_new))
		xkb_state_unref = wl_dyn_sym(lib, "xkb_state_unref", type_of(xkb_state_unref))
		xkb_state_update_mask = wl_dyn_sym(
			lib,
			"xkb_state_update_mask",
			type_of(xkb_state_update_mask),
		)
		xkb_state_key_get_utf8 = wl_dyn_sym(
			lib,
			"xkb_state_key_get_utf8",
			type_of(xkb_state_key_get_utf8),
		)
		xkb_state_mod_name_is_active = wl_dyn_sym(
			lib,
			"xkb_state_mod_name_is_active",
			type_of(xkb_state_mod_name_is_active),
		)
	}
	if lib, ok := dynlib.load_library("libwayland-cursor.so.0"); ok {
		wl_cursor_lib_handle = lib
		wl_cursor_theme_load = wl_dyn_sym(lib, "wl_cursor_theme_load", type_of(wl_cursor_theme_load))
		wl_cursor_theme_destroy = wl_dyn_sym(
			lib,
			"wl_cursor_theme_destroy",
			type_of(wl_cursor_theme_destroy),
		)
		wl_cursor_theme_get_cursor = wl_dyn_sym(
			lib,
			"wl_cursor_theme_get_cursor",
			type_of(wl_cursor_theme_get_cursor),
		)
		wl_cursor_image_get_buffer = wl_dyn_sym(
			lib,
			"wl_cursor_image_get_buffer",
			type_of(wl_cursor_image_get_buffer),
		)
	}
}

// ---------------------------------------------------------------------------
// libdecor-0 (client-side decorations), loaded dynamically
// ---------------------------------------------------------------------------

LIBDECOR_ERROR_COMPOSITOR_INCOMPATIBLE :: i32(0)
LIBDECOR_ERROR_INVALID_FRAME_CONFIGURATION :: i32(1)

LIBDECOR_WINDOW_STATE_NONE :: i32(0)
LIBDECOR_WINDOW_STATE_ACTIVE :: i32(1 << 0)
LIBDECOR_WINDOW_STATE_MAXIMIZED :: i32(1 << 1)
LIBDECOR_WINDOW_STATE_FULLSCREEN :: i32(1 << 2)
LIBDECOR_WINDOW_STATE_SUSPENDED :: i32(1 << 7)

LIBDECOR_RESIZE_EDGE_NONE :: i32(0)
LIBDECOR_RESIZE_EDGE_TOP :: i32(1)
LIBDECOR_RESIZE_EDGE_BOTTOM :: i32(2)
LIBDECOR_RESIZE_EDGE_LEFT :: i32(3)
LIBDECOR_RESIZE_EDGE_TOP_LEFT :: i32(4)
LIBDECOR_RESIZE_EDGE_BOTTOM_LEFT :: i32(5)
LIBDECOR_RESIZE_EDGE_RIGHT :: i32(6)
LIBDECOR_RESIZE_EDGE_TOP_RIGHT :: i32(7)
LIBDECOR_RESIZE_EDGE_BOTTOM_RIGHT :: i32(8)

LIBDECOR_ACTION_MOVE :: i32(1 << 0)
LIBDECOR_ACTION_RESIZE :: i32(1 << 1)
LIBDECOR_ACTION_MINIMIZE :: i32(1 << 2)
LIBDECOR_ACTION_FULLSCREEN :: i32(1 << 3)
LIBDECOR_ACTION_CLOSE :: i32(1 << 4)

Libdecor_Interface :: struct {
	error:     proc "c" (ctx: ^Libdecor, error: i32, message: cstring),
	reserved0: proc "c" (),
	reserved1: proc "c" (),
	reserved2: proc "c" (),
	reserved3: proc "c" (),
	reserved4: proc "c" (),
	reserved5: proc "c" (),
	reserved6: proc "c" (),
	reserved7: proc "c" (),
	reserved8: proc "c" (),
	reserved9: proc "c" (),
}

Libdecor_Frame_Interface :: struct {
	configure:     proc "c" (
		frame: ^Libdecor_Frame,
		configuration: ^Libdecor_Configuration,
		user_data: rawptr,
	),
	close:         proc "c" (frame: ^Libdecor_Frame, user_data: rawptr),
	commit:        proc "c" (frame: ^Libdecor_Frame, user_data: rawptr),
	dismiss_popup: proc "c" (frame: ^Libdecor_Frame, seat_name: cstring, user_data: rawptr),
	reserved0:     proc "c" (),
	reserved1:     proc "c" (),
	reserved2:     proc "c" (),
	reserved3:     proc "c" (),
	reserved4:     proc "c" (),
	reserved5:     proc "c" (),
	reserved6:     proc "c" (),
	reserved7:     proc "c" (),
	reserved8:     proc "c" (),
	reserved9:     proc "c" (),
}

Libdecor_New :: #type proc "c" (display: ^Wl_Display, iface: ^Libdecor_Interface) -> ^Libdecor
Libdecor_Unref :: #type proc "c" (ctx: ^Libdecor)
Libdecor_Get_Fd :: #type proc "c" (ctx: ^Libdecor) -> i32
Libdecor_Dispatch :: #type proc "c" (ctx: ^Libdecor, timeout: i32) -> i32
Libdecor_Decorate :: #type proc "c" (
	ctx: ^Libdecor,
	surface: ^Wl_Surface,
	iface: ^Libdecor_Frame_Interface,
	user_data: rawptr,
) -> ^Libdecor_Frame
Libdecor_Frame_Unref :: #type proc "c" (frame: ^Libdecor_Frame)
Libdecor_Frame_Set_Visibility :: #type proc "c" (frame: ^Libdecor_Frame, visible: bool)
Libdecor_Frame_Set_Title :: #type proc "c" (frame: ^Libdecor_Frame, title: cstring)
Libdecor_Frame_Set_App_Id :: #type proc "c" (frame: ^Libdecor_Frame, app_id: cstring)
Libdecor_Frame_Set_Capabilities :: #type proc "c" (frame: ^Libdecor_Frame, capabilities: i32)
Libdecor_Frame_Set_Min_Content_Size :: #type proc "c" (frame: ^Libdecor_Frame, w, h: i32)
Libdecor_Frame_Set_Max_Content_Size :: #type proc "c" (frame: ^Libdecor_Frame, w, h: i32)
Libdecor_Frame_Set_Maximized :: #type proc "c" (frame: ^Libdecor_Frame)
Libdecor_Frame_Unset_Maximized :: #type proc "c" (frame: ^Libdecor_Frame)
Libdecor_Frame_Set_Minimized :: #type proc "c" (frame: ^Libdecor_Frame)
Libdecor_Frame_Set_Fullscreen :: #type proc "c" (frame: ^Libdecor_Frame, output: ^Wl_Output)
Libdecor_Frame_Unset_Fullscreen :: #type proc "c" (frame: ^Libdecor_Frame)
Libdecor_Frame_Commit :: #type proc "c" (
	frame: ^Libdecor_Frame,
	state: ^Libdecor_State,
	configuration: ^Libdecor_Configuration,
)
Libdecor_Frame_Map :: #type proc "c" (frame: ^Libdecor_Frame)
Libdecor_Frame_Get_Xdg_Toplevel :: #type proc "c" (frame: ^Libdecor_Frame) -> ^Xdg_Toplevel
Libdecor_State_New :: #type proc "c" (width, height: i32) -> ^Libdecor_State
Libdecor_State_Free :: #type proc "c" (state: ^Libdecor_State)
Libdecor_Configuration_Get_Content_Size :: #type proc "c" (
	configuration: ^Libdecor_Configuration,
	frame: ^Libdecor_Frame,
	width, height: ^i32,
) -> bool
Libdecor_Configuration_Get_Window_State :: #type proc "c" (
	configuration: ^Libdecor_Configuration,
	window_state: ^i32,
) -> bool

libdecor_library: dynlib.Library
libdecor_loaded: bool
libdecor_new: Libdecor_New
libdecor_unref: Libdecor_Unref
libdecor_get_fd: Libdecor_Get_Fd
libdecor_dispatch: Libdecor_Dispatch
libdecor_decorate: Libdecor_Decorate
libdecor_frame_unref: Libdecor_Frame_Unref
libdecor_frame_set_visibility: Libdecor_Frame_Set_Visibility
libdecor_frame_set_title: Libdecor_Frame_Set_Title
libdecor_frame_set_app_id: Libdecor_Frame_Set_App_Id
libdecor_frame_set_capabilities: Libdecor_Frame_Set_Capabilities
libdecor_frame_set_min_content_size: Libdecor_Frame_Set_Min_Content_Size
libdecor_frame_set_max_content_size: Libdecor_Frame_Set_Max_Content_Size
libdecor_frame_set_maximized: Libdecor_Frame_Set_Maximized
libdecor_frame_unset_maximized: Libdecor_Frame_Unset_Maximized
libdecor_frame_set_minimized: Libdecor_Frame_Set_Minimized
libdecor_frame_set_fullscreen: Libdecor_Frame_Set_Fullscreen
libdecor_frame_unset_fullscreen: Libdecor_Frame_Unset_Fullscreen
libdecor_frame_commit: Libdecor_Frame_Commit
libdecor_frame_map: Libdecor_Frame_Map
libdecor_frame_get_xdg_toplevel: Libdecor_Frame_Get_Xdg_Toplevel
libdecor_state_new: Libdecor_State_New
libdecor_state_free: Libdecor_State_Free
libdecor_configuration_get_content_size: Libdecor_Configuration_Get_Content_Size
libdecor_configuration_get_window_state: Libdecor_Configuration_Get_Window_State

@(private = "file")
libdecor_sym :: proc(lib: dynlib.Library, name: string, $T: typeid) -> T {
	ptr, found := dynlib.symbol_address(lib, name)
	if !found || ptr == nil {return nil}
	return transmute(T)ptr
}

@(private = "file")
libdecor_load :: proc() -> bool {
	if libdecor_loaded {return true}
	lib, ok := dynlib.load_library("libdecor-0.so.0")
	if !ok {return false}
	libdecor_library = lib
	libdecor_new = libdecor_sym(lib, "libdecor_new", Libdecor_New)
	libdecor_unref = libdecor_sym(lib, "libdecor_unref", Libdecor_Unref)
	libdecor_get_fd = libdecor_sym(lib, "libdecor_get_fd", Libdecor_Get_Fd)
	libdecor_dispatch = libdecor_sym(lib, "libdecor_dispatch", Libdecor_Dispatch)
	libdecor_decorate = libdecor_sym(lib, "libdecor_decorate", Libdecor_Decorate)
	libdecor_frame_unref = libdecor_sym(lib, "libdecor_frame_unref", Libdecor_Frame_Unref)
	libdecor_frame_set_visibility = libdecor_sym(
		lib,
		"libdecor_frame_set_visibility",
		Libdecor_Frame_Set_Visibility,
	)
	libdecor_frame_set_title = libdecor_sym(
		lib,
		"libdecor_frame_set_title",
		Libdecor_Frame_Set_Title,
	)
	libdecor_frame_set_app_id = libdecor_sym(
		lib,
		"libdecor_frame_set_app_id",
		Libdecor_Frame_Set_App_Id,
	)
	libdecor_frame_set_capabilities = libdecor_sym(
		lib,
		"libdecor_frame_set_capabilities",
		Libdecor_Frame_Set_Capabilities,
	)
	libdecor_frame_set_min_content_size = libdecor_sym(
		lib,
		"libdecor_frame_set_min_content_size",
		Libdecor_Frame_Set_Min_Content_Size,
	)
	libdecor_frame_set_max_content_size = libdecor_sym(
		lib,
		"libdecor_frame_set_max_content_size",
		Libdecor_Frame_Set_Max_Content_Size,
	)
	libdecor_frame_set_maximized = libdecor_sym(
		lib,
		"libdecor_frame_set_maximized",
		Libdecor_Frame_Set_Maximized,
	)
	libdecor_frame_unset_maximized = libdecor_sym(
		lib,
		"libdecor_frame_unset_maximized",
		Libdecor_Frame_Unset_Maximized,
	)
	libdecor_frame_set_minimized = libdecor_sym(
		lib,
		"libdecor_frame_set_minimized",
		Libdecor_Frame_Set_Minimized,
	)
	libdecor_frame_set_fullscreen = libdecor_sym(
		lib,
		"libdecor_frame_set_fullscreen",
		Libdecor_Frame_Set_Fullscreen,
	)
	libdecor_frame_unset_fullscreen = libdecor_sym(
		lib,
		"libdecor_frame_unset_fullscreen",
		Libdecor_Frame_Unset_Fullscreen,
	)
	libdecor_frame_commit = libdecor_sym(lib, "libdecor_frame_commit", Libdecor_Frame_Commit)
	libdecor_frame_map = libdecor_sym(lib, "libdecor_frame_map", Libdecor_Frame_Map)
	libdecor_frame_get_xdg_toplevel = libdecor_sym(
		lib,
		"libdecor_frame_get_xdg_toplevel",
		Libdecor_Frame_Get_Xdg_Toplevel,
	)
	libdecor_state_new = libdecor_sym(lib, "libdecor_state_new", Libdecor_State_New)
	libdecor_state_free = libdecor_sym(lib, "libdecor_state_free", Libdecor_State_Free)
	libdecor_configuration_get_content_size = libdecor_sym(
		lib,
		"libdecor_configuration_get_content_size",
		Libdecor_Configuration_Get_Content_Size,
	)
	libdecor_configuration_get_window_state = libdecor_sym(
		lib,
		"libdecor_configuration_get_window_state",
		Libdecor_Configuration_Get_Window_State,
	)

	if libdecor_new == nil ||
	   libdecor_unref == nil ||
	   libdecor_get_fd == nil ||
	   libdecor_dispatch == nil ||
	   libdecor_decorate == nil ||
	   libdecor_frame_unref == nil ||
	   libdecor_frame_commit == nil ||
	   libdecor_frame_map == nil ||
	   libdecor_state_new == nil ||
	   libdecor_state_free == nil ||
	   libdecor_configuration_get_content_size == nil {
		dynlib.unload_library(lib)
		libdecor_library = nil
		return false
	}
	libdecor_loaded = true
	return true
}

@(private = "file")
libdecor_unload :: proc() {
	if libdecor_library != nil {
		dynlib.unload_library(libdecor_library)
		libdecor_library = nil
	}
	libdecor_loaded = false
}

// ---------------------------------------------------------------------------
// Protocol interface tables (xdg-shell + xdg-decoration)
// ---------------------------------------------------------------------------

Xdg_Wm_Base_Interface: Wl_Interface
Xdg_Surface_Interface: Wl_Interface
Xdg_Toplevel_Interface: Wl_Interface
Zxdg_Decoration_Manager_Interface: Wl_Interface
Zxdg_Toplevel_Decoration_Interface: Wl_Interface

Zwp_Pointer_Constraints_V1_Interface: Wl_Interface
Zwp_Locked_Pointer_V1_Interface: Wl_Interface
Zwp_Relative_Pointer_Manager_V1_Interface: Wl_Interface
Zwp_Relative_Pointer_V1_Interface: Wl_Interface
Wp_Pointer_Warp_V1_Interface: Wl_Interface
Xdg_Activation_V1_Interface: Wl_Interface
Xdg_Activation_Token_V1_Interface: Wl_Interface
Xdg_Toplevel_Icon_Manager_V1_Interface: Wl_Interface
Xdg_Toplevel_Icon_V1_Interface: Wl_Interface
Zxdg_Output_Manager_V1_Interface: Wl_Interface
Zxdg_Output_V1_Interface: Wl_Interface
Wp_Fractional_Scale_Manager_V1_Interface: Wl_Interface
Wp_Fractional_Scale_V1_Interface: Wl_Interface
Zwp_Tablet_Manager_V2_Interface: Wl_Interface
Zwp_Tablet_Seat_V2_Interface: Wl_Interface
Zwp_Tablet_V2_Interface: Wl_Interface
Zwp_Tablet_Tool_V2_Interface: Wl_Interface
Zwp_Tablet_Pad_V2_Interface: Wl_Interface
Zwp_Tablet_Pad_Group_V2_Interface: Wl_Interface
Zwp_Tablet_Pad_Ring_V2_Interface: Wl_Interface
Zwp_Tablet_Pad_Strip_V2_Interface: Wl_Interface
Zwp_Tablet_Pad_Dial_V2_Interface: Wl_Interface

pc_lock_pointer_types := [5]^Wl_Interface {
	&Zwp_Locked_Pointer_V1_Interface,
	&wl_surface_interface,
	&wl_pointer_interface,
	&wl_region_interface,
	nil,
}
pc_requests := [3]Wl_Message {
	{"destroy", "", nil},
	{"lock_pointer", "noo?ou", &pc_lock_pointer_types[0]},
	{"confine_pointer", "noo?ou", nil},
}
locked_pointer_set_region_types := [1]^Wl_Interface{&wl_region_interface}
locked_pointer_requests := [3]Wl_Message {
	{"destroy", "", nil},
	{"set_cursor_position_hint", "ff", nil},
	{"set_region", "?o", &locked_pointer_set_region_types[0]},
}
locked_pointer_events := [2]Wl_Message{{"locked", "", nil}, {"unlocked", "", nil}}

relative_manager_get_types := [2]^Wl_Interface {
	&Zwp_Relative_Pointer_V1_Interface,
	&wl_pointer_interface,
}
relative_manager_requests := [2]Wl_Message {
	{"destroy", "", nil},
	{"get_relative_pointer", "no", &relative_manager_get_types[0]},
}
relative_pointer_requests := [1]Wl_Message{{"destroy", "", nil}}
relative_pointer_events := [1]Wl_Message{{"relative_motion", "uuffff", nil}}

warp_pointer_types := [5]^Wl_Interface {
	&wl_surface_interface,
	&wl_pointer_interface,
	nil,
	nil,
	nil,
}
warp_requests := [2]Wl_Message {
	{"destroy", "", nil},
	{"warp_pointer", "ooffu", &warp_pointer_types[0]},
}

activation_get_token_types := [1]^Wl_Interface{&Xdg_Activation_Token_V1_Interface}
activation_activate_types := [2]^Wl_Interface{nil, &wl_surface_interface}
activation_requests := [3]Wl_Message {
	{"destroy", "", nil},
	{"get_activation_token", "n", &activation_get_token_types[0]},
	{"activate", "so", &activation_activate_types[0]},
}
activation_token_set_serial_types := [2]^Wl_Interface{nil, &wl_seat_interface}
activation_token_set_surface_types := [1]^Wl_Interface{&wl_surface_interface}
activation_token_requests := [5]Wl_Message {
	{"set_serial", "uo", &activation_token_set_serial_types[0]},
	{"set_app_id", "s", nil},
	{"set_surface", "o", &activation_token_set_surface_types[0]},
	{"commit", "", nil},
	{"destroy", "", nil},
}
activation_token_events := [1]Wl_Message{{"done", "s", nil}}

icon_manager_create_types := [1]^Wl_Interface{&Xdg_Toplevel_Icon_V1_Interface}
icon_manager_set_types := [2]^Wl_Interface {
	&Xdg_Toplevel_Interface,
	&Xdg_Toplevel_Icon_V1_Interface,
}
icon_manager_requests := [3]Wl_Message {
	{"destroy", "", nil},
	{"create_icon", "n", &icon_manager_create_types[0]},
	{"set_icon", "o?o", &icon_manager_set_types[0]},
}
icon_manager_events := [2]Wl_Message{{"icon_size", "i", nil}, {"done", "", nil}}
icon_add_buffer_types := [2]^Wl_Interface{&wl_buffer_interface, nil}
icon_requests := [3]Wl_Message {
	{"destroy", "", nil},
	{"set_name", "s", nil},
	{"add_buffer", "oi", &icon_add_buffer_types[0]},
}

xdg_output_get_types := [2]^Wl_Interface{&Zxdg_Output_V1_Interface, &wl_output_interface}
xdg_output_manager_requests := [2]Wl_Message {
	{"destroy", "", nil},
	{"get_xdg_output", "no", &xdg_output_get_types[0]},
}
xdg_output_requests := [1]Wl_Message{{"destroy", "", nil}}
xdg_output_events := [5]Wl_Message {
	{"logical_position", "ii", nil},
	{"logical_size", "ii", nil},
	{"done", "", nil},
	{"name", "2s", nil},
	{"description", "2s", nil},
}

frac_scale_get_types := [2]^Wl_Interface{&Wp_Fractional_Scale_V1_Interface, &wl_surface_interface}
frac_manager_requests := [2]Wl_Message {
	{"destroy", "", nil},
	{"get_fractional_scale", "no", &frac_scale_get_types[0]},
}
frac_scale_requests := [1]Wl_Message{{"destroy", "", nil}}
frac_scale_events := [1]Wl_Message{{"preferred_scale", "u", nil}}

tablet_manager_get_types := [2]^Wl_Interface{&Zwp_Tablet_Seat_V2_Interface, &wl_seat_interface}
tablet_manager_requests := [2]Wl_Message {
	{"get_tablet_seat", "no", &tablet_manager_get_types[0]},
	{"destroy", "", nil},
}
tablet_seat_tablet_types := [1]^Wl_Interface{&Zwp_Tablet_V2_Interface}
tablet_seat_tool_types := [1]^Wl_Interface{&Zwp_Tablet_Tool_V2_Interface}
tablet_seat_pad_types := [1]^Wl_Interface{&Zwp_Tablet_Pad_V2_Interface}
tablet_seat_requests := [1]Wl_Message{{"destroy", "", nil}}
tablet_seat_events := [3]Wl_Message {
	{"tablet_added", "n", &tablet_seat_tablet_types[0]},
	{"tool_added", "n", &tablet_seat_tool_types[0]},
	{"pad_added", "n", &tablet_seat_pad_types[0]},
}
tablet_requests := [1]Wl_Message{{"destroy", "", nil}}
tablet_events := [6]Wl_Message {
	{"name", "s", nil},
	{"id", "uu", nil},
	{"path", "s", nil},
	{"done", "", nil},
	{"removed", "", nil},
	{"bustype", "2u", nil},
}
tablet_tool_set_cursor_types := [5]^Wl_Interface{nil, &wl_surface_interface, nil, nil, nil}
tablet_tool_proximity_types := [3]^Wl_Interface{nil, &Zwp_Tablet_V2_Interface, &wl_surface_interface}
tablet_tool_requests := [2]Wl_Message {
	{"set_cursor", "u?oii", &tablet_tool_set_cursor_types[0]},
	{"destroy", "", nil},
}
tablet_tool_events := [19]Wl_Message {
	{"type", "u", nil},
	{"hardware_serial", "uu", nil},
	{"hardware_id_wacom", "uu", nil},
	{"capability", "u", nil},
	{"done", "", nil},
	{"removed", "", nil},
	{"proximity_in", "uoo", &tablet_tool_proximity_types[0]},
	{"proximity_out", "", nil},
	{"down", "u", nil},
	{"up", "", nil},
	{"motion", "ff", nil},
	{"pressure", "u", nil},
	{"distance", "u", nil},
	{"tilt", "ff", nil},
	{"rotation", "f", nil},
	{"slider", "i", nil},
	{"wheel", "fi", nil},
	{"button", "uuu", nil},
	{"frame", "u", nil},
}
tablet_pad_group_types := [1]^Wl_Interface{&Zwp_Tablet_Pad_Group_V2_Interface}
tablet_pad_enter_types := [3]^Wl_Interface{nil, &Zwp_Tablet_V2_Interface, &wl_surface_interface}
tablet_pad_leave_types := [2]^Wl_Interface{nil, &wl_surface_interface}
tablet_pad_requests := [2]Wl_Message {
	{"set_feedback", "usu", nil},
	{"destroy", "", nil},
}
tablet_pad_events := [8]Wl_Message {
	{"group", "n", &tablet_pad_group_types[0]},
	{"path", "s", nil},
	{"buttons", "u", nil},
	{"done", "", nil},
	{"button", "uuu", nil},
	{"enter", "uoo", &tablet_pad_enter_types[0]},
	{"leave", "uo", &tablet_pad_leave_types[0]},
	{"removed", "", nil},
}
tablet_pad_group_ring_types := [1]^Wl_Interface{&Zwp_Tablet_Pad_Ring_V2_Interface}
tablet_pad_group_strip_types := [1]^Wl_Interface{&Zwp_Tablet_Pad_Strip_V2_Interface}
tablet_pad_group_dial_types := [1]^Wl_Interface{&Zwp_Tablet_Pad_Dial_V2_Interface}
tablet_pad_group_requests := [1]Wl_Message{{"destroy", "", nil}}
tablet_pad_group_events := [7]Wl_Message {
	{"buttons", "a", nil},
	{"ring", "n", &tablet_pad_group_ring_types[0]},
	{"strip", "n", &tablet_pad_group_strip_types[0]},
	{"modes", "u", nil},
	{"done", "", nil},
	{"mode_switch", "uuu", nil},
	{"dial", "2n", &tablet_pad_group_dial_types[0]},
}
tablet_pad_ring_requests := [2]Wl_Message {
	{"set_feedback", "su", nil},
	{"destroy", "", nil},
}
tablet_pad_ring_events := [4]Wl_Message {
	{"source", "u", nil},
	{"angle", "f", nil},
	{"stop", "", nil},
	{"frame", "u", nil},
}
tablet_pad_strip_requests := [2]Wl_Message {
	{"set_feedback", "su", nil},
	{"destroy", "", nil},
}
tablet_pad_strip_events := [4]Wl_Message {
	{"source", "u", nil},
	{"position", "u", nil},
	{"stop", "", nil},
	{"frame", "u", nil},
}
tablet_pad_dial_requests := [2]Wl_Message {
	{"set_feedback", "su", nil},
	{"destroy", "", nil},
}
tablet_pad_dial_events := [2]Wl_Message {
	{"delta", "i", nil},
	{"frame", "u", nil},
}

xdg_wm_base_get_xdg_surface_types := [2]^Wl_Interface {
	&Xdg_Surface_Interface,
	&wl_surface_interface,
}
xdg_wm_base_requests := [4]Wl_Message {
	{"destroy", "", nil},
	{"create_positioner", "n", nil},
	{"get_xdg_surface", "no", &xdg_wm_base_get_xdg_surface_types[0]},
	{"pong", "u", nil},
}
xdg_wm_base_events := [1]Wl_Message{{"ping", "u", nil}}

xdg_surface_get_toplevel_types := [1]^Wl_Interface{&Xdg_Toplevel_Interface}
xdg_surface_requests := [5]Wl_Message {
	{"destroy", "", nil},
	{"get_toplevel", "n", &xdg_surface_get_toplevel_types[0]},
	{"get_popup", "n?oo", nil},
	{"set_window_geometry", "iiii", nil},
	{"ack_configure", "u", nil},
}
xdg_surface_events := [1]Wl_Message{{"configure", "u", nil}}

xdg_toplevel_show_menu_types := [4]^Wl_Interface{&wl_seat_interface, nil, nil, nil}
xdg_toplevel_move_types := [2]^Wl_Interface{&wl_seat_interface, nil}
xdg_toplevel_resize_types := [3]^Wl_Interface{&wl_seat_interface, nil, nil}
xdg_toplevel_fullscreen_types := [1]^Wl_Interface{&wl_output_interface}
xdg_toplevel_requests := [14]Wl_Message {
	{"destroy", "", nil},
	{"set_parent", "?o", nil},
	{"set_title", "s", nil},
	{"set_app_id", "s", nil},
	{"show_window_menu", "ouii", &xdg_toplevel_show_menu_types[0]},
	{"move", "ou", &xdg_toplevel_move_types[0]},
	{"resize", "ouu", &xdg_toplevel_resize_types[0]},
	{"set_max_size", "ii", nil},
	{"set_min_size", "ii", nil},
	{"set_maximized", "", nil},
	{"unset_maximized", "", nil},
	{"set_fullscreen", "?o", &xdg_toplevel_fullscreen_types[0]},
	{"unset_fullscreen", "", nil},
	{"set_minimized", "", nil},
}
xdg_toplevel_events := [4]Wl_Message {
	{"configure", "iia", nil},
	{"close", "", nil},
	{"configure_bounds", "4ii", nil},
	{"wm_capabilities", "5a", nil},
}

zxdg_decoration_manager_get_toplevel_types := [2]^Wl_Interface {
	&Zxdg_Toplevel_Decoration_Interface,
	&Xdg_Toplevel_Interface,
}
zxdg_decoration_manager_requests := [2]Wl_Message {
	{"destroy", "", nil},
	{"get_toplevel_decoration", "no", &zxdg_decoration_manager_get_toplevel_types[0]},
}
zxdg_toplevel_decoration_requests := [3]Wl_Message {
	{"destroy", "", nil},
	{"set_mode", "u", nil},
	{"unset_mode", "", nil},
}
zxdg_toplevel_decoration_events := [1]Wl_Message{{"configure", "u", nil}}

@(private = "file")
init_xdg_interfaces :: proc() {
	Xdg_Wm_Base_Interface = {
		name         = "xdg_wm_base",
		version      = 7,
		method_count = 4,
		methods      = &xdg_wm_base_requests[0],
		event_count  = 1,
		events       = &xdg_wm_base_events[0],
	}
	Xdg_Surface_Interface = {
		name         = "xdg_surface",
		version      = 7,
		method_count = 5,
		methods      = &xdg_surface_requests[0],
		event_count  = 1,
		events       = &xdg_surface_events[0],
	}
	Xdg_Toplevel_Interface = {
		name         = "xdg_toplevel",
		version      = 7,
		method_count = 14,
		methods      = &xdg_toplevel_requests[0],
		event_count  = 4,
		events       = &xdg_toplevel_events[0],
	}
	Wp_Fractional_Scale_Manager_V1_Interface = {
		name         = "wp_fractional_scale_manager_v1",
		version      = 1,
		method_count = 2,
		methods      = &frac_manager_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Wp_Fractional_Scale_V1_Interface = {
		name         = "wp_fractional_scale_v1",
		version      = 1,
		method_count = 1,
		methods      = &frac_scale_requests[0],
		event_count  = 1,
		events       = &frac_scale_events[0],
	}
	Zxdg_Decoration_Manager_Interface = {
		name         = "zxdg_decoration_manager_v1",
		version      = 1,
		method_count = 2,
		methods      = &zxdg_decoration_manager_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Zxdg_Toplevel_Decoration_Interface = {
		name         = "zxdg_toplevel_decoration_v1",
		version      = 1,
		method_count = 3,
		methods      = &zxdg_toplevel_decoration_requests[0],
		event_count  = 1,
		events       = &zxdg_toplevel_decoration_events[0],
	}
	Zwp_Pointer_Constraints_V1_Interface = {
		name         = "zwp_pointer_constraints_v1",
		version      = 1,
		method_count = 3,
		methods      = &pc_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Zwp_Locked_Pointer_V1_Interface = {
		name         = "zwp_locked_pointer_v1",
		version      = 1,
		method_count = 3,
		methods      = &locked_pointer_requests[0],
		event_count  = 2,
		events       = &locked_pointer_events[0],
	}
	Zwp_Relative_Pointer_Manager_V1_Interface = {
		name         = "zwp_relative_pointer_manager_v1",
		version      = 1,
		method_count = 2,
		methods      = &relative_manager_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Zwp_Relative_Pointer_V1_Interface = {
		name         = "zwp_relative_pointer_v1",
		version      = 1,
		method_count = 1,
		methods      = &relative_pointer_requests[0],
		event_count  = 1,
		events       = &relative_pointer_events[0],
	}
	Wp_Pointer_Warp_V1_Interface = {
		name         = "wp_pointer_warp_v1",
		version      = 1,
		method_count = 2,
		methods      = &warp_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Xdg_Activation_V1_Interface = {
		name         = "xdg_activation_v1",
		version      = 1,
		method_count = 3,
		methods      = &activation_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Xdg_Activation_Token_V1_Interface = {
		name         = "xdg_activation_token_v1",
		version      = 1,
		method_count = 5,
		methods      = &activation_token_requests[0],
		event_count  = 1,
		events       = &activation_token_events[0],
	}
	Xdg_Toplevel_Icon_Manager_V1_Interface = {
		name         = "xdg_toplevel_icon_manager_v1",
		version      = 1,
		method_count = 3,
		methods      = &icon_manager_requests[0],
		event_count  = 2,
		events       = &icon_manager_events[0],
	}
	Xdg_Toplevel_Icon_V1_Interface = {
		name         = "xdg_toplevel_icon_v1",
		version      = 1,
		method_count = 3,
		methods      = &icon_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Zxdg_Output_Manager_V1_Interface = {
		name         = "zxdg_output_manager_v1",
		version      = 3,
		method_count = 2,
		methods      = &xdg_output_manager_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Zxdg_Output_V1_Interface = {
		name         = "zxdg_output_v1",
		version      = 3,
		method_count = 1,
		methods      = &xdg_output_requests[0],
		event_count  = 5,
		events       = &xdg_output_events[0],
	}
}

@(private = "file")
init_tablet_interfaces :: proc() {
	Zwp_Tablet_Manager_V2_Interface = {
		name         = "zwp_tablet_manager_v2",
		version      = 2,
		method_count = 2,
		methods      = &tablet_manager_requests[0],
		event_count  = 0,
		events       = nil,
	}
	Zwp_Tablet_Seat_V2_Interface = {
		name         = "zwp_tablet_seat_v2",
		version      = 2,
		method_count = 1,
		methods      = &tablet_seat_requests[0],
		event_count  = 3,
		events       = &tablet_seat_events[0],
	}
	Zwp_Tablet_V2_Interface = {
		name         = "zwp_tablet_v2",
		version      = 2,
		method_count = 1,
		methods      = &tablet_requests[0],
		event_count  = 6,
		events       = &tablet_events[0],
	}
	Zwp_Tablet_Tool_V2_Interface = {
		name         = "zwp_tablet_tool_v2",
		version      = 2,
		method_count = 2,
		methods      = &tablet_tool_requests[0],
		event_count  = 19,
		events       = &tablet_tool_events[0],
	}
	Zwp_Tablet_Pad_V2_Interface = {
		name         = "zwp_tablet_pad_v2",
		version      = 2,
		method_count = 2,
		methods      = &tablet_pad_requests[0],
		event_count  = 8,
		events       = &tablet_pad_events[0],
	}
	Zwp_Tablet_Pad_Group_V2_Interface = {
		name         = "zwp_tablet_pad_group_v2",
		version      = 2,
		method_count = 1,
		methods      = &tablet_pad_group_requests[0],
		event_count  = 7,
		events       = &tablet_pad_group_events[0],
	}
	Zwp_Tablet_Pad_Ring_V2_Interface = {
		name         = "zwp_tablet_pad_ring_v2",
		version      = 2,
		method_count = 2,
		methods      = &tablet_pad_ring_requests[0],
		event_count  = 4,
		events       = &tablet_pad_ring_events[0],
	}
	Zwp_Tablet_Pad_Strip_V2_Interface = {
		name         = "zwp_tablet_pad_strip_v2",
		version      = 2,
		method_count = 2,
		methods      = &tablet_pad_strip_requests[0],
		event_count  = 4,
		events       = &tablet_pad_strip_events[0],
	}
	Zwp_Tablet_Pad_Dial_V2_Interface = {
		name         = "zwp_tablet_pad_dial_v2",
		version      = 2,
		method_count = 2,
		methods      = &tablet_pad_dial_requests[0],
		event_count  = 2,
		events       = &tablet_pad_dial_events[0],
	}
}

// ---------------------------------------------------------------------------
// wl_proxy_marshal_flags: destroy the local proxy after sending the request.
WL_MARSHAL_FLAG_DESTROY :: u32(1)

// Request wrappers (equivalent to the generated inline functions)
// ---------------------------------------------------------------------------

@(private = "file")
as_proxy :: proc(p: rawptr) -> ^Wl_Proxy {return (^Wl_Proxy)(p)}

@(private = "file")
wl_registry_bind :: proc(
	registry: ^Wl_Registry,
	name: u32,
	interface: ^Wl_Interface,
	version: u32,
) -> ^Wl_Proxy {
	return wl_proxy_marshal_flags(
		as_proxy(registry),
		0,
		interface,
		version,
		0,
		name,
		interface.name,
		version,
		rawptr(nil),
	)
}

@(private = "file")
wl_compositor_create_surface :: proc(compositor: ^Wl_Compositor) -> ^Wl_Surface {
	return (^Wl_Surface)(
		wl_proxy_marshal_flags(
			as_proxy(compositor),
			0,
			&wl_surface_interface,
			wl_proxy_get_version(as_proxy(compositor)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
wl_compositor_create_region :: proc(compositor: ^Wl_Compositor) -> ^Wl_Region {
	return (^Wl_Region)(
		wl_proxy_marshal_flags(
			as_proxy(compositor),
			1,
			&wl_region_interface,
			wl_proxy_get_version(as_proxy(compositor)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
wl_surface_attach :: proc(surface: ^Wl_Surface, buffer: ^Wl_Buffer, x, y: i32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		1,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		0,
		buffer,
		x,
		y,
	)
}

@(private = "file")
wl_surface_damage :: proc(surface: ^Wl_Surface, x, y, w, h: i32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		2,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		0,
		x,
		y,
		w,
		h,
	)
}

@(private = "file")
wl_surface_commit :: proc(surface: ^Wl_Surface) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		6,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		0,
	)
}

@(private = "file")
wl_surface_set_input_region :: proc(surface: ^Wl_Surface, region: ^Wl_Region) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		5,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		0,
		region,
	)
}

@(private = "file")
wl_surface_destroy :: proc(surface: ^Wl_Surface) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		0,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
wl_surface_set_buffer_scale :: proc(surface: ^Wl_Surface, scale: i32) {
	if wl_proxy_get_version(as_proxy(surface)) < 3 {return}
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		8,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		0,
		scale,
	)
}

@(private = "file")
wl_surface_frame :: proc(surface: ^Wl_Surface) -> ^Wl_Callback {
	return (^Wl_Callback)(
		wl_proxy_marshal_flags(
			as_proxy(surface),
			3,
			&wl_callback_interface,
			wl_proxy_get_version(as_proxy(surface)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
wl_region_destroy :: proc(region: ^Wl_Region) {
	_ = wl_proxy_marshal_flags(
		as_proxy(region),
		0,
		nil,
		wl_proxy_get_version(as_proxy(region)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
wl_shm_create_pool :: proc(shm: ^Wl_Shm, fd: i32, size: i32) -> ^Wl_Shm_Pool {
	return (^Wl_Shm_Pool)(
		wl_proxy_marshal_flags(
			as_proxy(shm),
			0,
			&wl_shm_pool_interface,
			wl_proxy_get_version(as_proxy(shm)),
			0,
			rawptr(nil),
			fd,
			size,
		),
	)
}

@(private = "file")
wl_shm_pool_create_buffer :: proc(
	pool: ^Wl_Shm_Pool,
	offset, width, height, stride: i32,
	format: u32,
) -> ^Wl_Buffer {
	return (^Wl_Buffer)(
		wl_proxy_marshal_flags(
			as_proxy(pool),
			0,
			&wl_buffer_interface,
			wl_proxy_get_version(as_proxy(pool)),
			0,
			rawptr(nil),
			offset,
			width,
			height,
			stride,
			format,
		),
	)
}

@(private = "file")
wl_shm_pool_destroy :: proc(pool: ^Wl_Shm_Pool) {
	_ = wl_proxy_marshal_flags(
		as_proxy(pool),
		1,
		nil,
		wl_proxy_get_version(as_proxy(pool)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
wl_buffer_destroy :: proc(buffer: ^Wl_Buffer) {
	_ = wl_proxy_marshal_flags(
		as_proxy(buffer),
		0,
		nil,
		wl_proxy_get_version(as_proxy(buffer)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
wl_seat_get_pointer :: proc(seat: ^Wl_Seat) -> ^Wl_Pointer {
	return (^Wl_Pointer)(
		wl_proxy_marshal_flags(
			as_proxy(seat),
			0,
			&wl_pointer_interface,
			wl_proxy_get_version(as_proxy(seat)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
wl_seat_get_touch :: proc(seat: ^Wl_Seat) -> ^Wl_Touch {
	return (^Wl_Touch)(
		wl_proxy_marshal_flags(
			as_proxy(seat),
			2,
			&wl_touch_interface,
			wl_proxy_get_version(as_proxy(seat)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
wl_seat_get_keyboard :: proc(seat: ^Wl_Seat) -> ^Wl_Keyboard {
	return (^Wl_Keyboard)(
		wl_proxy_marshal_flags(
			as_proxy(seat),
			1,
			&wl_keyboard_interface,
			wl_proxy_get_version(as_proxy(seat)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
wl_pointer_set_cursor :: proc(
	pointer: ^Wl_Pointer,
	serial: u32,
	surface: ^Wl_Surface,
	hot_x, hot_y: i32,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(pointer),
		0,
		nil,
		wl_proxy_get_version(as_proxy(pointer)),
		0,
		serial,
		surface,
		hot_x,
		hot_y,
	)
}

@(private = "file")
wl_output_release :: proc(output: ^Wl_Output) {
	// wl_output.release exists since version 3.
	if wl_proxy_get_version(as_proxy(output)) < 3 {return}
	_ = wl_proxy_marshal_flags(
		as_proxy(output),
		0,
		nil,
		wl_proxy_get_version(as_proxy(output)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
wl_data_device_manager_create_data_source :: proc(
	manager: ^Wl_Data_Device_Manager,
) -> ^Wl_Data_Source {
	return (^Wl_Data_Source)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			0,
			&wl_data_source_interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
wl_data_device_manager_get_data_device :: proc(
	manager: ^Wl_Data_Device_Manager,
	seat: ^Wl_Seat,
) -> ^Wl_Data_Device {
	return (^Wl_Data_Device)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			1,
			&wl_data_device_interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
			seat,
		),
	)
}

@(private = "file")
wl_data_device_set_selection :: proc(
	device: ^Wl_Data_Device,
	source: ^Wl_Data_Source,
	serial: u32,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(device),
		1,
		nil,
		wl_proxy_get_version(as_proxy(device)),
		0,
		source,
		serial,
	)
}

@(private = "file")
wl_data_offer_accept :: proc(offer: ^Wl_Data_Offer, serial: u32, mime: cstring) {
	_ = wl_proxy_marshal_flags(
		as_proxy(offer),
		0,
		nil,
		wl_proxy_get_version(as_proxy(offer)),
		0,
		serial,
		mime,
	)
}

@(private = "file")
wl_data_offer_receive :: proc(offer: ^Wl_Data_Offer, mime: cstring, fd: i32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(offer),
		1,
		nil,
		wl_proxy_get_version(as_proxy(offer)),
		0,
		mime,
		fd,
	)
}

@(private = "file")
wl_data_offer_destroy :: proc(offer: ^Wl_Data_Offer) {
	// DESTROY makes libwayland destroy the local proxy after sending the
	// request. Without it the id stays occupied in the object map and the
	// compositor's reuse of that id for the next offer is fatal (EINVAL).
	_ = wl_proxy_marshal_flags(
		as_proxy(offer),
		2,
		nil,
		wl_proxy_get_version(as_proxy(offer)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
wl_data_source_offer :: proc(source: ^Wl_Data_Source, mime: cstring) {
	_ = wl_proxy_marshal_flags(
		as_proxy(source),
		0,
		nil,
		wl_proxy_get_version(as_proxy(source)),
		0,
		mime,
	)
}

@(private = "file")
wl_data_source_destroy :: proc(source: ^Wl_Data_Source) {
	_ = wl_proxy_marshal_flags(
		as_proxy(source),
		1,
		nil,
		wl_proxy_get_version(as_proxy(source)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
xdg_wm_base_get_xdg_surface :: proc(wm: ^Xdg_Wm_Base, surface: ^Wl_Surface) -> ^Xdg_Surface {
	return (^Xdg_Surface)(
		wl_proxy_marshal_flags(
			as_proxy(wm),
			2,
			&Xdg_Surface_Interface,
			wl_proxy_get_version(as_proxy(wm)),
			0,
			rawptr(nil),
			surface,
		),
	)
}

@(private = "file")
xdg_wm_base_pong :: proc(wm: ^Xdg_Wm_Base, serial: u32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(wm),
		3,
		nil,
		wl_proxy_get_version(as_proxy(wm)),
		0,
		serial,
	)
}

@(private = "file")
xdg_surface_get_toplevel :: proc(surface: ^Xdg_Surface) -> ^Xdg_Toplevel {
	return (^Xdg_Toplevel)(
		wl_proxy_marshal_flags(
			as_proxy(surface),
			1,
			&Xdg_Toplevel_Interface,
			wl_proxy_get_version(as_proxy(surface)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
xdg_surface_set_window_geometry :: proc(surface: ^Xdg_Surface, x, y, w, h: i32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		3,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		0,
		x,
		y,
		w,
		h,
	)
}

@(private = "file")
xdg_surface_ack_configure :: proc(surface: ^Xdg_Surface, serial: u32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		4,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		0,
		serial,
	)
}

@(private = "file")
xdg_surface_destroy :: proc(surface: ^Xdg_Surface) {
	_ = wl_proxy_marshal_flags(
		as_proxy(surface),
		0,
		nil,
		wl_proxy_get_version(as_proxy(surface)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
xdg_toplevel_set_title :: proc(toplevel: ^Xdg_Toplevel, title: cstring) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		2,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
		title,
	)
}

@(private = "file")
xdg_toplevel_set_app_id :: proc(toplevel: ^Xdg_Toplevel, app_id: cstring) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		3,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
		app_id,
	)
}

@(private = "file")
xdg_toplevel_move :: proc(toplevel: ^Xdg_Toplevel, seat: ^Wl_Seat, serial: u32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		5,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
		seat,
		serial,
	)
}

@(private = "file")
xdg_toplevel_resize :: proc(toplevel: ^Xdg_Toplevel, seat: ^Wl_Seat, serial: u32, edges: u32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		6,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
		seat,
		serial,
		edges,
	)
}

@(private = "file")
xdg_toplevel_set_max_size :: proc(toplevel: ^Xdg_Toplevel, w, h: i32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		7,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
		w,
		h,
	)
}

@(private = "file")
xdg_toplevel_set_min_size :: proc(toplevel: ^Xdg_Toplevel, w, h: i32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		8,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
		w,
		h,
	)
}

@(private = "file")
xdg_toplevel_set_maximized :: proc(toplevel: ^Xdg_Toplevel) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		9,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
	)
}

@(private = "file")
xdg_toplevel_unset_maximized :: proc(toplevel: ^Xdg_Toplevel) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		10,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
	)
}

@(private = "file")
xdg_toplevel_set_fullscreen :: proc(toplevel: ^Xdg_Toplevel, output: ^Wl_Output) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		11,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
		output,
	)
}

@(private = "file")
xdg_toplevel_unset_fullscreen :: proc(toplevel: ^Xdg_Toplevel) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		12,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
	)
}

@(private = "file")
xdg_toplevel_set_minimized :: proc(toplevel: ^Xdg_Toplevel) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		13,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		0,
	)
}

@(private = "file")
xdg_toplevel_destroy :: proc(toplevel: ^Xdg_Toplevel) {
	_ = wl_proxy_marshal_flags(
		as_proxy(toplevel),
		0,
		nil,
		wl_proxy_get_version(as_proxy(toplevel)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zxdg_decoration_manager_get_toplevel_decoration :: proc(
	manager: ^Zxdg_Decoration_Manager,
	toplevel: ^Xdg_Toplevel,
) -> ^Zxdg_Toplevel_Decoration {
	return (^Zxdg_Toplevel_Decoration)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			1,
			&Zxdg_Toplevel_Decoration_Interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
			toplevel,
		),
	)
}

@(private = "file")
zxdg_toplevel_decoration_set_mode :: proc(dec: ^Zxdg_Toplevel_Decoration, mode: u32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(dec),
		1,
		nil,
		wl_proxy_get_version(as_proxy(dec)),
		0,
		mode,
	)
}

@(private = "file")
zxdg_toplevel_decoration_destroy :: proc(dec: ^Zxdg_Toplevel_Decoration) {
	_ = wl_proxy_marshal_flags(
		as_proxy(dec),
		0,
		nil,
		wl_proxy_get_version(as_proxy(dec)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_pointer_constraints_lock_pointer :: proc(
	manager: ^Zwp_Pointer_Constraints_V1,
	surface: ^Wl_Surface,
	pointer: ^Wl_Pointer,
	lifetime: u32,
) -> ^Zwp_Locked_Pointer_V1 {
	return (^Zwp_Locked_Pointer_V1)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			1,
			&Zwp_Locked_Pointer_V1_Interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
			surface,
			pointer,
			rawptr(nil),
			lifetime,
		),
	)
}

@(private = "file")
zwp_locked_pointer_destroy :: proc(locked: ^Zwp_Locked_Pointer_V1) {
	_ = wl_proxy_marshal_flags(
		as_proxy(locked),
		0,
		nil,
		wl_proxy_get_version(as_proxy(locked)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_relative_pointer_manager_get :: proc(
	manager: ^Zwp_Relative_Pointer_Manager_V1,
	pointer: ^Wl_Pointer,
) -> ^Zwp_Relative_Pointer_V1 {
	return (^Zwp_Relative_Pointer_V1)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			1,
			&Zwp_Relative_Pointer_V1_Interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
			pointer,
		),
	)
}

@(private = "file")
zwp_relative_pointer_destroy :: proc(relative: ^Zwp_Relative_Pointer_V1) {
	_ = wl_proxy_marshal_flags(
		as_proxy(relative),
		0,
		nil,
		wl_proxy_get_version(as_proxy(relative)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
wp_pointer_warp :: proc(
	warp: ^Wp_Pointer_Warp_V1,
	surface: ^Wl_Surface,
	pointer: ^Wl_Pointer,
	x, y: i32,
	serial: u32,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(warp),
		1,
		nil,
		wl_proxy_get_version(as_proxy(warp)),
		0,
		surface,
		pointer,
		x,
		y,
		serial,
	)
}

@(private = "file")
xdg_activation_get_token :: proc(activation: ^Xdg_Activation_V1) -> ^Xdg_Activation_Token_V1 {
	return (^Xdg_Activation_Token_V1)(
		wl_proxy_marshal_flags(
			as_proxy(activation),
			1,
			&Xdg_Activation_Token_V1_Interface,
			wl_proxy_get_version(as_proxy(activation)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
xdg_activation_activate :: proc(
	activation: ^Xdg_Activation_V1,
	token: cstring,
	surface: ^Wl_Surface,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(activation),
		2,
		nil,
		wl_proxy_get_version(as_proxy(activation)),
		0,
		token,
		surface,
	)
}

@(private = "file")
xdg_activation_token_set_serial :: proc(
	token: ^Xdg_Activation_Token_V1,
	serial: u32,
	seat: ^Wl_Seat,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(token),
		0,
		nil,
		wl_proxy_get_version(as_proxy(token)),
		0,
		serial,
		seat,
	)
}

@(private = "file")
xdg_activation_token_set_app_id :: proc(token: ^Xdg_Activation_Token_V1, app_id: cstring) {
	_ = wl_proxy_marshal_flags(
		as_proxy(token),
		1,
		nil,
		wl_proxy_get_version(as_proxy(token)),
		0,
		app_id,
	)
}

@(private = "file")
xdg_activation_token_set_surface :: proc(
	token: ^Xdg_Activation_Token_V1,
	surface: ^Wl_Surface,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(token),
		2,
		nil,
		wl_proxy_get_version(as_proxy(token)),
		0,
		surface,
	)
}

@(private = "file")
xdg_activation_token_commit :: proc(token: ^Xdg_Activation_Token_V1) {
	_ = wl_proxy_marshal_flags(
		as_proxy(token),
		3,
		nil,
		wl_proxy_get_version(as_proxy(token)),
		0,
	)
}

@(private = "file")
xdg_activation_token_destroy :: proc(token: ^Xdg_Activation_Token_V1) {
	_ = wl_proxy_marshal_flags(
		as_proxy(token),
		4,
		nil,
		wl_proxy_get_version(as_proxy(token)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
xdg_toplevel_icon_manager_create_icon :: proc(
	manager: ^Xdg_Toplevel_Icon_Manager_V1,
) -> ^Xdg_Toplevel_Icon_V1 {
	return (^Xdg_Toplevel_Icon_V1)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			1,
			&Xdg_Toplevel_Icon_V1_Interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
		),
	)
}

@(private = "file")
xdg_toplevel_icon_manager_set_icon :: proc(
	manager: ^Xdg_Toplevel_Icon_Manager_V1,
	toplevel: ^Xdg_Toplevel,
	icon: ^Xdg_Toplevel_Icon_V1,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(manager),
		2,
		nil,
		wl_proxy_get_version(as_proxy(manager)),
		0,
		toplevel,
		icon,
	)
}

@(private = "file")
xdg_toplevel_icon_add_buffer :: proc(
	icon: ^Xdg_Toplevel_Icon_V1,
	buffer: ^Wl_Buffer,
	scale: i32,
) {
	_ = wl_proxy_marshal_flags(
		as_proxy(icon),
		2,
		nil,
		wl_proxy_get_version(as_proxy(icon)),
		0,
		buffer,
		scale,
	)
}

@(private = "file")
xdg_toplevel_icon_destroy :: proc(icon: ^Xdg_Toplevel_Icon_V1) {
	_ = wl_proxy_marshal_flags(
		as_proxy(icon),
		0,
		nil,
		wl_proxy_get_version(as_proxy(icon)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zxdg_output_manager_get :: proc(
	manager: ^Zxdg_Output_Manager_V1,
	output: ^Wl_Output,
) -> ^Zxdg_Output_V1 {
	return (^Zxdg_Output_V1)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			1,
			&Zxdg_Output_V1_Interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
			output,
		),
	)
}

@(private = "file")
zxdg_output_destroy :: proc(output: ^Zxdg_Output_V1) {
	_ = wl_proxy_marshal_flags(
		as_proxy(output),
		0,
		nil,
		wl_proxy_get_version(as_proxy(output)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_locked_pointer_set_hint :: proc(locked: ^Zwp_Locked_Pointer_V1, x, y: i32) {
	_ = wl_proxy_marshal_flags(
		as_proxy(locked),
		1,
		nil,
		wl_proxy_get_version(as_proxy(locked)),
		0,
		x,
		y,
	)
}

@(private = "file")
wp_fractional_scale_manager_get :: proc(
	manager: ^Wp_Fractional_Scale_Manager_V1,
	surface: ^Wl_Surface,
) -> ^Wp_Fractional_Scale_V1 {
	return (^Wp_Fractional_Scale_V1)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			1,
			&Wp_Fractional_Scale_V1_Interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
			surface,
		),
	)
}

@(private = "file")
wp_fractional_scale_destroy :: proc(obj: ^Wp_Fractional_Scale_V1) {
	_ = wl_proxy_marshal_flags(
		as_proxy(obj),
		0,
		nil,
		wl_proxy_get_version(as_proxy(obj)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_manager_get_tablet_seat :: proc(
	manager: ^Zwp_Tablet_Manager_V2,
	seat: ^Wl_Seat,
) -> ^Zwp_Tablet_Seat_V2 {
	return (^Zwp_Tablet_Seat_V2)(
		wl_proxy_marshal_flags(
			as_proxy(manager),
			0,
			&Zwp_Tablet_Seat_V2_Interface,
			wl_proxy_get_version(as_proxy(manager)),
			0,
			rawptr(nil),
			seat,
		),
	)
}

@(private = "file")
zwp_tablet_manager_destroy :: proc(manager: ^Zwp_Tablet_Manager_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(manager),
		1,
		nil,
		wl_proxy_get_version(as_proxy(manager)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_seat_destroy :: proc(seat: ^Zwp_Tablet_Seat_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(seat),
		0,
		nil,
		wl_proxy_get_version(as_proxy(seat)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_destroy :: proc(tablet: ^Zwp_Tablet_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(tablet),
		0,
		nil,
		wl_proxy_get_version(as_proxy(tablet)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_tool_destroy :: proc(tool: ^Zwp_Tablet_Tool_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(tool),
		1,
		nil,
		wl_proxy_get_version(as_proxy(tool)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_pad_destroy :: proc(pad: ^Zwp_Tablet_Pad_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(pad),
		1,
		nil,
		wl_proxy_get_version(as_proxy(pad)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_pad_group_destroy :: proc(group: ^Zwp_Tablet_Pad_Group_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(group),
		0,
		nil,
		wl_proxy_get_version(as_proxy(group)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_pad_ring_destroy :: proc(ring: ^Zwp_Tablet_Pad_Ring_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(ring),
		1,
		nil,
		wl_proxy_get_version(as_proxy(ring)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_pad_strip_destroy :: proc(strip: ^Zwp_Tablet_Pad_Strip_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(strip),
		1,
		nil,
		wl_proxy_get_version(as_proxy(strip)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

@(private = "file")
zwp_tablet_pad_dial_destroy :: proc(dial: ^Zwp_Tablet_Pad_Dial_V2) {
	_ = wl_proxy_marshal_flags(
		as_proxy(dial),
		1,
		nil,
		wl_proxy_get_version(as_proxy(dial)),
		WL_MARSHAL_FLAG_DESTROY,
	)
}

// ---------------------------------------------------------------------------
// Cursor helpers
// ---------------------------------------------------------------------------

Wl_Cursor_Image_Data :: struct {
	width:     u32,
	height:    u32,
	hotspot_x: u32,
	hotspot_y: u32,
	delay:     u32,
}

Wl_Cursor_Data :: struct {
	image_count: u32,
	images:      [^]^Wl_Cursor_Image_Data,
	name:        cstring,
}

// ---------------------------------------------------------------------------
// Wayland platform types
// ---------------------------------------------------------------------------

Wayland_Output :: struct {
	proxy:        ^Wl_Output,
	registry_name: u32,
	xdg_output:   ^Zxdg_Output_V1,
	xdg_done:     bool,
	x, y:         i32,
	w, h:         i32,
	phys_w:       i32,
	phys_h:       i32,
	scale:        i32,
	refresh:      f32,
	done:         bool,
	name:         [128]u8,
	name_len:     int,
	logical_x:    i32,
	logical_y:    i32,
	logical_w:    i32,
	logical_h:    i32,
	has_logical:  bool,
	xdg_name:     [128]u8,
	xdg_name_len: int,
}

Wayland_Mouse :: struct {
	cursor: ^Wl_Cursor,
	buffer: ^Wl_Buffer,
	data:   [^]u8,
	size:   uint,
	width:  i32,
	height: i32,
	hot_x:  i32,
	hot_y:  i32,
	owned:  bool,
}

Activation_Request :: struct {
	token:   ^Xdg_Activation_Token_V1,
	surface: ^Wl_Surface,
	done:    bool,
}

Wl_Buffer_Slot :: struct {
	win:   ^Window,
	index: i32,
}

Touch_Track :: struct {
	id:  u32,
	win: ^Window,
	x:   i32,
	y:   i32,
}

Pen_Track :: struct {
	obj:             ^Zwp_Tablet_Tool_V2,
	id:              u32,
	tool:            Pen_Tool,
	tablet:          ^Zwp_Tablet_V2,
	pending_tablet:  ^Zwp_Tablet_V2,
	win:             ^Window,
	pending_win:     ^Window,
	x:               i32,
	y:               i32,
	pressure:        f32,
	tilt_x:          f32,
	tilt_y:          f32,
	rotation:        f32,
	down:            bool,
	pending_down:    bool,
	has_pending_down: bool,
	in_proximity:    bool,
	pending_in:      bool,
	has_pending_in:  bool,
	dirty:           bool,
	old_x:           i32,
	old_y:           i32,
	old_tilt_x:      f32,
	old_tilt_y:      f32,
	old_rotation:    f32,
	has_old:         bool,
	suppressed:      bool,
	flushing:        bool,
}

Tablet_Pad_Group_Track :: struct {
	group:  ^Zwp_Tablet_Pad_Group_V2,
	rings:  [dynamic]^Zwp_Tablet_Pad_Ring_V2,
	strips: [dynamic]^Zwp_Tablet_Pad_Strip_V2,
	dials:  [dynamic]^Zwp_Tablet_Pad_Dial_V2,
}

Tablet_Pad_Track :: struct {
	pad:    ^Zwp_Tablet_Pad_V2,
	groups: [dynamic]Tablet_Pad_Group_Track,
}

Wl_Window_Pair :: struct {
	surface: ^Wl_Surface,
	win:     ^Window,
}

Wl_Monitor_Snap :: struct {
	node:         ^Monitor_Node,
	disconnected: bool,
}

Global_Kind :: enum u8 {
	Compositor,
	Shm,
	Seat,
	Output,
	Xdg_Wm_Base,
	Decoration_Manager,
	Data_Device_Manager,
	Pointer_Constraints,
	Relative_Pointer_Manager,
	Pointer_Warp,
	Activation,
	Icon_Manager,
	Xdg_Output_Manager,
	Fractional_Scale_Manager,
	Tablet_Manager,
}

Wl_Global_Entry :: struct {
	name: u32,
	kind: Global_Kind,
}

Wayland_Info :: struct {
	wl_display:                  ^Wl_Display,
	wl_registry:                 ^Wl_Registry,
	wl_compositor:               ^Wl_Compositor,
	wl_shm:                      ^Wl_Shm,
	wl_seat:                     ^Wl_Seat,
	wl_pointer:                  ^Wl_Pointer,
	cursor_surface:              ^Wl_Surface,
	wl_keyboard:                 ^Wl_Keyboard,
	wl_xdg_wm_base:              ^Xdg_Wm_Base,
	wl_decoration_manager:       ^Zxdg_Decoration_Manager,
	wl_data_device_manager:      ^Wl_Data_Device_Manager,
	wl_data_device:              ^Wl_Data_Device,
	wl_data_source:              ^Wl_Data_Source,
	wl_data_offer:               ^Wl_Data_Offer,
	wl_pending_offer:            ^Wl_Data_Offer,
	wl_pending_mimes:            [16]string,
	wl_pending_mime_count:       int,
	wl_clip_mimes:               [16]string,
	wl_clip_mime_count:          int,
	wl_dnd_mimes:                [16]string,
	wl_dnd_mime_count:           int,
	wl_selection:                Transfer_Data,
	wl_dnd_offer:                ^Wl_Data_Offer,
	wl_dnd_win:                  ^Window,
	wl_dnd_serial:               u32,
	wl_dnd_x:                    i32,
	wl_dnd_y:                    i32,
	wl_dnd_type:                 Transfer_Type,
	wl_dnd_mime:                 string,
	wl_keymap_data:              rawptr,
	wl_keymap_size:              uint,
	wl_xkb_context:              ^Xkb_Context,
	wl_xkb_keymap:               ^Xkb_Keymap,
	wl_xkb_state:                ^Xkb_State,
	wl_pointer_serial:           u32,
	wl_pointer_inside:           ^Window,
	wl_error_reported:           bool,
	wl_cursor_hot_x:             i32,
	wl_cursor_hot_y:             i32,
	wl_cursor_hidden:            bool,
	wl_pointer_x:                f32,
	wl_pointer_y:                f32,
	wl_enter_serial:             u32,
	wl_last_serial:              u32,
	wl_focus_window:             ^Window,
	wl_pointer_constraints:      ^Zwp_Pointer_Constraints_V1,
	wl_relative_pointer_manager: ^Zwp_Relative_Pointer_Manager_V1,
	wl_relative_pointer:         ^Zwp_Relative_Pointer_V1,
	wl_relative_win:             ^Window,
	wl_pointer_warp:             ^Wp_Pointer_Warp_V1,
	wl_touch:                    ^Wl_Touch,
	wl_touches:                  [dynamic]Touch_Track,
	wl_tablet_manager:           ^Zwp_Tablet_Manager_V2,
	wl_tablet_seat:              ^Zwp_Tablet_Seat_V2,
	wl_tablets:                  [dynamic]^Zwp_Tablet_V2,
	wl_pens:                     [dynamic]Pen_Track,
	wl_pen_next_id:              u32,
	wl_pads:                     [dynamic]Tablet_Pad_Track,
	wl_pointer_version:          u32,
	wl_axis_cont:                [2]f32,
	wl_axis_disc:                [2]i32,
	wl_axis_src:                 [2]u32,
	wl_fractional_manager:       ^Wp_Fractional_Scale_Manager_V1,
	wl_globals:                  [dynamic]Wl_Global_Entry,
	wl_seat_name:                u32,
	wl_icon_sizes:               [dynamic]i32,
	wl_libdecor_failed:          bool,
	wl_activation:               ^Xdg_Activation_V1,
	wl_activation_requests:      [dynamic]^Activation_Request,
	wl_icon_manager:             ^Xdg_Toplevel_Icon_Manager_V1,
	wl_xdg_output_manager:       ^Zxdg_Output_Manager_V1,
	wl_cursor_theme:             ^Wl_Cursor_Theme,
	wl_cursor_size:              i32,
	wl_windows:                  map[^Wl_Surface]^Window,
	wl_outputs:                  [dynamic]^Wayland_Output,
	wl_event_wait_stop:          [2]posix.FD,
	wl_stop_flag:                bool,
	wl_dispatching:              bool,
	wl_saved_context:            runtime.Context,
	wl_libdecor:                 ^Libdecor,
	wl_libdecor_active:          bool,
	wl_libdecor_requested:       bool,
	wl_egl_display:              egl.Display,
}

Wayland_Window :: struct {
	wl_surface:        ^Wl_Surface,
	wl_xdg_surface:    ^Xdg_Surface,
	wl_xdg_toplevel:   ^Xdg_Toplevel,
	wl_decoration:     ^Zxdg_Toplevel_Decoration,
	wl_decoration_mode: u32,
	wl_buffer:         ^Wl_Buffer,
	wl_buffer_data:    [^]u8,
	wl_buffer_size:    uint,
	wl_buffer_b:       ^Wl_Buffer,
	wl_buffer_b_data:  [^]u8,
	wl_buffer_b_size:  uint,
	wl_released:       [2]bool,
	wl_active_b:       bool,
	wl_slots:          [2]Wl_Buffer_Slot,
	wl_frame_pending:  bool,
	wl_pending_commit: bool,
	wl_pending_idx:    bool,
	wl_buffer_w:       i32,
	wl_buffer_h:       i32,
	wl_pending_w:      i32,
	wl_pending_h:      i32,
	wl_ack_serial:     u32,
	wl_ack_pending:    bool,
	wl_resizing:       bool,
	wl_configured:     bool,
	wl_mapped:         bool,
	wl_hidden:         bool,
	wl_maximized:      bool,
	wl_fullscreen:     bool,
	wl_activated:      bool,
	wl_minimized:      bool,
	wl_suspended:      bool,
	wl_scale:          i32,
	wl_pref_scale:     i32,
	wl_frac_scale:     u32,
	wl_scale_f:        f32,
	wl_output:         ^Wl_Output,
	wl_frac_obj:       ^Wp_Fractional_Scale_V1,
	wl_expect_gl:      bool,
	wl_wm_caps:        u32,
	wl_wm_caps_set:    bool,
	wl_bounds_w:       i32,
	wl_bounds_h:       i32,
	wl_locked_pointer: ^Zwp_Locked_Pointer_V1,
	wl_icon:           ^Xdg_Toplevel_Icon_V1,
	wl_icon_buffer:    ^Wl_Buffer,
	wl_icon_data:      [^]u8,
	wl_icon_size:      uint,
	wl_libdecor_frame: ^Libdecor_Frame,
}

Wayland_Native_Image :: struct {
	wl_data:   [^]u8,
	wl_size:   uint,
	wl_format: Format,
}

// ---------------------------------------------------------------------------
// Event listener layouts (must match the C ABI exactly)
// ---------------------------------------------------------------------------

Wl_Registry_Listener :: struct {
	global:        proc "c" (
		data: rawptr,
		registry: ^Wl_Registry,
		name: u32,
		interface: cstring,
		version: u32,
	),
	global_remove: proc "c" (data: rawptr, registry: ^Wl_Registry, name: u32),
}

Wl_Shm_Listener :: struct {
	format: proc "c" (data: rawptr, shm: ^Wl_Shm, format: u32),
}

Wl_Seat_Listener :: struct {
	capabilities: proc "c" (data: rawptr, seat: ^Wl_Seat, capabilities: u32),
	name:         proc "c" (data: rawptr, seat: ^Wl_Seat, name: cstring),
}

Wl_Pointer_Listener :: struct {
	enter:         proc "c" (
		data: rawptr,
		pointer: ^Wl_Pointer,
		serial: u32,
		surface: ^Wl_Surface,
		sx: i32,
		sy: i32,
	),
	leave:         proc "c" (
		data: rawptr,
		pointer: ^Wl_Pointer,
		serial: u32,
		surface: ^Wl_Surface,
	),
	motion:        proc "c" (data: rawptr, pointer: ^Wl_Pointer, time: u32, sx: i32, sy: i32),
	button:        proc "c" (
		data: rawptr,
		pointer: ^Wl_Pointer,
		serial: u32,
		time: u32,
		button: u32,
		state: u32,
	),
	axis:          proc "c" (
		data: rawptr,
		pointer: ^Wl_Pointer,
		time: u32,
		axis: u32,
		value: i32,
	),
	frame:         proc "c" (data: rawptr, pointer: ^Wl_Pointer),
	axis_source:   proc "c" (data: rawptr, pointer: ^Wl_Pointer, source: u32),
	axis_stop:     proc "c" (data: rawptr, pointer: ^Wl_Pointer, time: u32, axis: u32),
	axis_discrete: proc "c" (data: rawptr, pointer: ^Wl_Pointer, axis: u32, discrete: i32),
	axis_value:    proc "c" (
		data: rawptr,
		pointer: ^Wl_Pointer,
		axis: u32,
		value: i32,
	),
}

Wl_Touch_Listener :: struct {
	down:        proc "c" (
		data: rawptr,
		touch: ^Wl_Touch,
		serial: u32,
		time: u32,
		surface: ^Wl_Surface,
		id: i32,
		x: i32,
		y: i32,
	),
	up:          proc "c" (data: rawptr, touch: ^Wl_Touch, serial: u32, time: u32, id: i32),
	motion:      proc "c" (data: rawptr, touch: ^Wl_Touch, time: u32, id: i32, x: i32, y: i32),
	frame:       proc "c" (data: rawptr, touch: ^Wl_Touch),
	cancel:      proc "c" (data: rawptr, touch: ^Wl_Touch),
	shape:       proc "c" (data: rawptr, touch: ^Wl_Touch, id: i32, major: i32, minor: i32),
	orientation: proc "c" (data: rawptr, touch: ^Wl_Touch, id: i32, orientation: i32),
}

Zwp_Tablet_Seat_Listener :: struct {
	tablet_added: proc "c" (data: rawptr, seat: ^Zwp_Tablet_Seat_V2, tablet: ^Zwp_Tablet_V2),
	tool_added:   proc "c" (data: rawptr, seat: ^Zwp_Tablet_Seat_V2, tool: ^Zwp_Tablet_Tool_V2),
	pad_added:    proc "c" (data: rawptr, seat: ^Zwp_Tablet_Seat_V2, pad: ^Zwp_Tablet_Pad_V2),
}

Zwp_Tablet_Listener :: struct {
	name:    proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, name: cstring),
	id:      proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, vid: u32, pid: u32),
	path:    proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, path: cstring),
	done:    proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2),
	removed: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2),
	bustype: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, bustype: u32),
}

Zwp_Tablet_Tool_Listener :: struct {
	type:              proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, tool_type: u32),
	hardware_serial:   proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, hi: u32, lo: u32),
	hardware_id_wacom: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, hi: u32, lo: u32),
	capability:        proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, capability: u32),
	done:              proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2),
	removed:           proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2),
	proximity_in:      proc "c" (
		data: rawptr,
		tool: ^Zwp_Tablet_Tool_V2,
		serial: u32,
		tablet: ^Zwp_Tablet_V2,
		surface: ^Wl_Surface,
	),
	proximity_out:     proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2),
	down:              proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, serial: u32),
	up:                proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2),
	motion:            proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, x: i32, y: i32),
	pressure:          proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, pressure: u32),
	distance:          proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, distance: u32),
	tilt:              proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, tilt_x: i32, tilt_y: i32),
	rotation:          proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, degrees: i32),
	slider:            proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, position: i32),
	wheel:             proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, degrees: i32, clicks: i32),
	button:            proc "c" (
		data: rawptr,
		tool: ^Zwp_Tablet_Tool_V2,
		serial: u32,
		button: u32,
		state: u32,
	),
	frame:             proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, time: u32),
}

Zwp_Tablet_Pad_Listener :: struct {
	group:   proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2, group: ^Zwp_Tablet_Pad_Group_V2),
	path:    proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2, path: cstring),
	buttons: proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2, buttons: u32),
	done:    proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2),
	button:  proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2, time: u32, button: u32, state: u32),
	enter:   proc "c" (
		data: rawptr,
		pad: ^Zwp_Tablet_Pad_V2,
		serial: u32,
		tablet: ^Zwp_Tablet_V2,
		surface: ^Wl_Surface,
	),
	leave:   proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2, serial: u32, surface: ^Wl_Surface),
	removed: proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2),
}

Zwp_Tablet_Pad_Group_Listener :: struct {
	buttons:     proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2, buttons: ^Wl_Array),
	ring:        proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2, ring: ^Zwp_Tablet_Pad_Ring_V2),
	strip:       proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2, strip: ^Zwp_Tablet_Pad_Strip_V2),
	modes:       proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2, modes: u32),
	done:        proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2),
	mode_switch: proc "c" (
		data: rawptr,
		group: ^Zwp_Tablet_Pad_Group_V2,
		time: u32,
		serial: u32,
		mode: u32,
	),
	dial:        proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2, dial: ^Zwp_Tablet_Pad_Dial_V2),
}

Zwp_Tablet_Pad_Ring_Listener :: struct {
	source: proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2, source: u32),
	angle:  proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2, degrees: i32),
	stop:   proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2),
	frame:  proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2, time: u32),
}

Zwp_Tablet_Pad_Strip_Listener :: struct {
	source:   proc "c" (data: rawptr, strip: ^Zwp_Tablet_Pad_Strip_V2, source: u32),
	position: proc "c" (data: rawptr, strip: ^Zwp_Tablet_Pad_Strip_V2, position: u32),
	stop:     proc "c" (data: rawptr, strip: ^Zwp_Tablet_Pad_Strip_V2),
	frame:    proc "c" (data: rawptr, strip: ^Zwp_Tablet_Pad_Strip_V2, time: u32),
}

Zwp_Tablet_Pad_Dial_Listener :: struct {
	delta: proc "c" (data: rawptr, dial: ^Zwp_Tablet_Pad_Dial_V2, value120: i32),
	frame: proc "c" (data: rawptr, dial: ^Zwp_Tablet_Pad_Dial_V2, time: u32),
}

Wl_Surface_Listener :: struct {
	enter:                     proc "c" (data: rawptr, surface: ^Wl_Surface, output: ^Wl_Output),
	leave:                     proc "c" (data: rawptr, surface: ^Wl_Surface, output: ^Wl_Output),
	preferred_buffer_scale:    proc "c" (data: rawptr, surface: ^Wl_Surface, factor: i32),
	preferred_buffer_transform: proc "c" (data: rawptr, surface: ^Wl_Surface, transform: u32),
}

Wl_Buffer_Listener :: struct {
	release: proc "c" (data: rawptr, buffer: ^Wl_Buffer),
}

Wl_Callback_Listener :: struct {
	done: proc "c" (data: rawptr, callback: ^Wl_Callback, time: u32),
}

Wp_Fractional_Scale_Listener :: struct {
	preferred_scale: proc "c" (data: rawptr, obj: ^Wp_Fractional_Scale_V1, scale: u32),
}

Wl_Keyboard_Listener :: struct {
	keymap:      proc "c" (
		data: rawptr,
		keyboard: ^Wl_Keyboard,
		format: u32,
		fd: i32,
		size: u32,
	),
	enter:       proc "c" (
		data: rawptr,
		keyboard: ^Wl_Keyboard,
		serial: u32,
		surface: ^Wl_Surface,
		keys: ^Wl_Array,
	),
	leave:       proc "c" (
		data: rawptr,
		keyboard: ^Wl_Keyboard,
		serial: u32,
		surface: ^Wl_Surface,
	),
	key:         proc "c" (
		data: rawptr,
		keyboard: ^Wl_Keyboard,
		serial: u32,
		time: u32,
		key: u32,
		state: u32,
	),
	modifiers:   proc "c" (
		data: rawptr,
		keyboard: ^Wl_Keyboard,
		serial: u32,
		depressed: u32,
		latched: u32,
		locked: u32,
		group: u32,
	),
	repeat_info: proc "c" (data: rawptr, keyboard: ^Wl_Keyboard, rate: i32, delay: i32),
}

Wl_Output_Listener :: struct {
	geometry: proc "c" (
		data: rawptr,
		output: ^Wl_Output,
		x, y: i32,
		phys_w, phys_h: i32,
		subpixel: i32,
		make: cstring,
		model: cstring,
		transform: i32,
	),
	mode:     proc "c" (
		data: rawptr,
		output: ^Wl_Output,
		flags: u32,
		width, height: i32,
		refresh: i32,
	),
	done:     proc "c" (data: rawptr, output: ^Wl_Output),
	scale:    proc "c" (data: rawptr, output: ^Wl_Output, factor: i32),
	name:     proc "c" (data: rawptr, output: ^Wl_Output, name: cstring),
	description: proc "c" (data: rawptr, output: ^Wl_Output, description: cstring),
}

Xdg_Wm_Base_Listener :: struct {
	ping: proc "c" (data: rawptr, wm: ^Xdg_Wm_Base, serial: u32),
}

Xdg_Surface_Listener :: struct {
	configure: proc "c" (data: rawptr, surface: ^Xdg_Surface, serial: u32),
}

Xdg_Toplevel_Listener :: struct {
	configure: proc "c" (
		data: rawptr,
		toplevel: ^Xdg_Toplevel,
		width, height: i32,
		states: ^Wl_Array,
	),
	close:     proc "c" (data: rawptr, toplevel: ^Xdg_Toplevel),
	configure_bounds: proc "c" (
		data: rawptr,
		toplevel: ^Xdg_Toplevel,
		width, height: i32,
	),
	wm_capabilities: proc "c" (
		data: rawptr,
		toplevel: ^Xdg_Toplevel,
		capabilities: ^Wl_Array,
	),
}

Zxdg_Toplevel_Decoration_Listener :: struct {
	configure: proc "c" (data: rawptr, dec: ^Zxdg_Toplevel_Decoration, mode: u32),
}

Wl_Data_Offer_Listener :: struct {
	offer: proc "c" (data: rawptr, offer: ^Wl_Data_Offer, mime: cstring),
}

Wl_Data_Source_Listener :: struct {
	target:    proc "c" (data: rawptr, source: ^Wl_Data_Source, mime: cstring),
	send:      proc "c" (data: rawptr, source: ^Wl_Data_Source, mime: cstring, fd: i32),
	cancelled: proc "c" (data: rawptr, source: ^Wl_Data_Source),
}

Wl_Data_Device_Listener :: struct {
	data_offer: proc "c" (data: rawptr, device: ^Wl_Data_Device, offer: ^Wl_Data_Offer),
	enter:      proc "c" (
		data: rawptr,
		device: ^Wl_Data_Device,
		serial: u32,
		surface: ^Wl_Surface,
		x: i32,
		y: i32,
		offer: ^Wl_Data_Offer,
	),
	leave:      proc "c" (data: rawptr, device: ^Wl_Data_Device),
	motion:     proc "c" (data: rawptr, device: ^Wl_Data_Device, time: u32, x: i32, y: i32),
	drop:       proc "c" (data: rawptr, device: ^Wl_Data_Device),
	selection:  proc "c" (data: rawptr, device: ^Wl_Data_Device, offer: ^Wl_Data_Offer),
}

Zwp_Locked_Pointer_Listener :: struct {
	locked:   proc "c" (data: rawptr, locked: ^Zwp_Locked_Pointer_V1),
	unlocked: proc "c" (data: rawptr, locked: ^Zwp_Locked_Pointer_V1),
}

Zwp_Relative_Pointer_Listener :: struct {
	relative_motion: proc "c" (
		data: rawptr,
		relative: ^Zwp_Relative_Pointer_V1,
		time_hi: u32,
		time_lo: u32,
		dx: i32,
		dy: i32,
		dx_unaccel: i32,
		dy_unaccel: i32,
	),
}

Xdg_Activation_Token_Listener :: struct {
	done: proc "c" (data: rawptr, token: ^Xdg_Activation_Token_V1, token_str: cstring),
}

Xdg_Output_Listener :: struct {
	logical_position: proc "c" (data: rawptr, output: ^Zxdg_Output_V1, x: i32, y: i32),
	logical_size:     proc "c" (
		data: rawptr,
		output: ^Zxdg_Output_V1,
		width: i32,
		height: i32,
	),
	done:             proc "c" (data: rawptr, output: ^Zxdg_Output_V1),
	name:             proc "c" (data: rawptr, output: ^Zxdg_Output_V1, name: cstring),
	description:      proc "c" (data: rawptr, output: ^Zxdg_Output_V1, description: cstring),
}

Xdg_Toplevel_Icon_Manager_Listener :: struct {
	icon_size: proc "c" (data: rawptr, manager: ^Xdg_Toplevel_Icon_Manager_V1, size: i32),
	done:      proc "c" (data: rawptr, manager: ^Xdg_Toplevel_Icon_Manager_V1),
}

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

WL_SEAT_CAPABILITY_POINTER :: u32(1)
WL_SEAT_CAPABILITY_KEYBOARD :: u32(2)
WL_SEAT_CAPABILITY_TOUCH :: u32(4)

ZWP_TABLET_TOOL_V2_TYPE_PEN :: u32(0x140)
ZWP_TABLET_TOOL_V2_TYPE_ERASER :: u32(0x141)
ZWP_TABLET_TOOL_V2_TYPE_BRUSH :: u32(0x142)
ZWP_TABLET_TOOL_V2_TYPE_PENCIL :: u32(0x143)
ZWP_TABLET_TOOL_V2_TYPE_AIRBRUSH :: u32(0x144)
ZWP_TABLET_TOOL_V2_TYPE_FINGER :: u32(0x145)
ZWP_TABLET_TOOL_V2_TYPE_MOUSE :: u32(0x146)
ZWP_TABLET_TOOL_V2_TYPE_LENS :: u32(0x147)

WL_POINTER_BUTTON_STATE_RELEASED :: u32(0)
WL_POINTER_BUTTON_STATE_PRESSED :: u32(1)

WL_KEYBOARD_KEY_STATE_RELEASED :: u32(0)
WL_KEYBOARD_KEY_STATE_PRESSED :: u32(1)

WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1 :: u32(1)

WL_SHM_FORMAT_ARGB8888 :: u32(0)
WL_SHM_FORMAT_XRGB8888 :: u32(1)

XDG_TOPLEVEL_STATE_MAXIMIZED :: u32(1)
XDG_TOPLEVEL_STATE_FULLSCREEN :: u32(2)
XDG_TOPLEVEL_STATE_RESIZING :: u32(3)
XDG_TOPLEVEL_STATE_ACTIVATED :: u32(4)
XDG_TOPLEVEL_STATE_SUSPENDED :: u32(9)

XDG_WM_CAPABILITY_WINDOW_MENU :: u32(1)
XDG_WM_CAPABILITY_MAXIMIZE :: u32(2)
XDG_WM_CAPABILITY_FULLSCREEN :: u32(3)
XDG_WM_CAPABILITY_MINIMIZE :: u32(4)

ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE :: u32(1)
ZXDG_TOPLEVEL_DECORATION_V1_MODE_SERVER_SIDE :: u32(2)

XDG_TOPLEVEL_RESIZE_EDGE_TOP :: u32(1)
XDG_TOPLEVEL_RESIZE_EDGE_BOTTOM :: u32(2)
XDG_TOPLEVEL_RESIZE_EDGE_LEFT :: u32(4)
XDG_TOPLEVEL_RESIZE_EDGE_TOP_LEFT :: u32(5)
XDG_TOPLEVEL_RESIZE_EDGE_BOTTOM_LEFT :: u32(6)
XDG_TOPLEVEL_RESIZE_EDGE_RIGHT :: u32(8)
XDG_TOPLEVEL_RESIZE_EDGE_TOP_RIGHT :: u32(9)
XDG_TOPLEVEL_RESIZE_EDGE_BOTTOM_RIGHT :: u32(10)

BTN_LEFT :: u32(0x110)
BTN_RIGHT :: u32(0x111)
BTN_MIDDLE :: u32(0x112)
BTN_SIDE :: u32(0x113)
BTN_EXTRA :: u32(0x114)

// Listener tables must outlive the proxies: libwayland keeps the pointer.
g_registry_listener := Wl_Registry_Listener {
	global        = registry_global,
	global_remove = registry_global_remove,
}
g_shm_listener := Wl_Shm_Listener {
	format = shm_format,
}
g_seat_listener := Wl_Seat_Listener {
	capabilities = seat_capabilities,
	name         = seat_name,
}
g_output_listener := Wl_Output_Listener {
	geometry = output_geometry,
	mode     = output_mode,
	done     = output_done,
	scale    = output_scale,
	name     = output_name,
	description = output_description,
}
g_wm_base_listener := Xdg_Wm_Base_Listener {
	ping = xdg_wm_base_ping,
}
g_pointer_listener := Wl_Pointer_Listener {
	enter         = pointer_enter,
	leave         = pointer_leave,
	motion        = pointer_motion,
	button        = pointer_button,
	axis          = pointer_axis,
	frame         = pointer_frame,
	axis_source   = pointer_axis_source,
	axis_stop     = pointer_axis_stop,
	axis_discrete = pointer_axis_discrete,
	axis_value    = pointer_axis_value,
}
g_keyboard_listener := Wl_Keyboard_Listener {
	keymap      = keyboard_keymap,
	enter       = keyboard_enter,
	leave       = keyboard_leave,
	key         = keyboard_key,
	modifiers   = keyboard_modifiers,
	repeat_info = keyboard_repeat_info,
}
g_data_offer_listener := Wl_Data_Offer_Listener {
	offer = data_offer_offer,
}
g_data_device_listener := Wl_Data_Device_Listener {
	data_offer = data_device_data_offer,
	enter      = data_device_enter,
	leave      = data_device_leave,
	motion     = data_device_motion,
	drop       = data_device_drop,
	selection  = data_device_selection,
}
g_data_source_listener := Wl_Data_Source_Listener {
	target    = data_source_target,
	send      = data_source_send,
	cancelled = data_source_cancelled,
}
g_xdg_surface_listener := Xdg_Surface_Listener {
	configure = xdg_surface_configure,
}
g_xdg_toplevel_listener := Xdg_Toplevel_Listener {
	configure = xdg_toplevel_configure,
	close     = xdg_toplevel_close,
	configure_bounds = xdg_toplevel_configure_bounds,
	wm_capabilities = xdg_toplevel_wm_capabilities,
}
g_touch_listener := Wl_Touch_Listener {
	down        = touch_down,
	up          = touch_up,
	motion      = touch_motion,
	frame       = touch_frame,
	cancel      = touch_cancel,
	shape       = touch_shape,
	orientation = touch_orientation,
}
g_tablet_seat_listener := Zwp_Tablet_Seat_Listener {
	tablet_added = tablet_seat_tablet_added,
	tool_added   = tablet_seat_tool_added,
	pad_added    = tablet_seat_pad_added,
}
g_tablet_listener := Zwp_Tablet_Listener {
	name    = tablet_name,
	id      = tablet_id,
	path    = tablet_path,
	done    = tablet_done,
	removed = tablet_removed,
	bustype = tablet_bustype,
}
g_tablet_tool_listener := Zwp_Tablet_Tool_Listener {
	type              = tablet_tool_type,
	hardware_serial   = tablet_tool_hardware_serial,
	hardware_id_wacom = tablet_tool_hardware_id_wacom,
	capability        = tablet_tool_capability,
	done              = tablet_tool_done,
	removed           = tablet_tool_removed,
	proximity_in      = tablet_tool_proximity_in,
	proximity_out     = tablet_tool_proximity_out,
	down              = tablet_tool_down,
	up                = tablet_tool_up,
	motion            = tablet_tool_motion,
	pressure          = tablet_tool_pressure,
	distance          = tablet_tool_distance,
	tilt              = tablet_tool_tilt,
	rotation          = tablet_tool_rotation,
	slider            = tablet_tool_slider,
	wheel             = tablet_tool_wheel,
	button            = tablet_tool_button,
	frame             = tablet_tool_frame,
}
g_tablet_pad_listener := Zwp_Tablet_Pad_Listener {
	group   = tablet_pad_group,
	path    = tablet_pad_path,
	buttons = tablet_pad_buttons,
	done    = tablet_pad_done,
	button  = tablet_pad_button,
	enter   = tablet_pad_enter,
	leave   = tablet_pad_leave,
	removed = tablet_pad_removed,
}
g_tablet_pad_group_listener := Zwp_Tablet_Pad_Group_Listener {
	buttons     = tablet_pad_group_buttons,
	ring        = tablet_pad_group_ring,
	strip       = tablet_pad_group_strip,
	modes       = tablet_pad_group_modes,
	done        = tablet_pad_group_done,
	mode_switch = tablet_pad_group_mode_switch,
	dial        = tablet_pad_group_dial,
}
g_tablet_pad_ring_listener := Zwp_Tablet_Pad_Ring_Listener {
	source = tablet_pad_ring_source,
	angle  = tablet_pad_ring_angle,
	stop   = tablet_pad_ring_stop,
	frame  = tablet_pad_ring_frame,
}
g_tablet_pad_strip_listener := Zwp_Tablet_Pad_Strip_Listener {
	source   = tablet_pad_strip_source,
	position = tablet_pad_strip_position,
	stop     = tablet_pad_strip_stop,
	frame    = tablet_pad_strip_frame,
}
g_tablet_pad_dial_listener := Zwp_Tablet_Pad_Dial_Listener {
	delta = tablet_pad_dial_delta,
	frame = tablet_pad_dial_frame,
}
g_surface_listener := Wl_Surface_Listener {
	enter                      = surface_enter,
	leave                      = surface_leave,
	preferred_buffer_scale     = surface_preferred_scale,
	preferred_buffer_transform = surface_preferred_transform,
}
g_buffer_listener := Wl_Buffer_Listener {
	release = buffer_release,
}
g_callback_listener := Wl_Callback_Listener {
	done = frame_callback_done,
}
g_fractional_listener := Wp_Fractional_Scale_Listener {
	preferred_scale = fractional_preferred_scale,
}
g_decoration_listener := Zxdg_Toplevel_Decoration_Listener {
	configure = zxdg_toplevel_decoration_configure,
}
g_locked_pointer_listener := Zwp_Locked_Pointer_Listener {
	locked   = locked_pointer_locked,
	unlocked = locked_pointer_unlocked,
}
g_relative_pointer_listener := Zwp_Relative_Pointer_Listener {
	relative_motion = relative_pointer_motion,
}
g_activation_token_listener := Xdg_Activation_Token_Listener {
	done = activation_token_done,
}
g_xdg_output_listener := Xdg_Output_Listener {
	logical_position = xdg_output_logical_position,
	logical_size     = xdg_output_logical_size,
	done             = xdg_output_done,
	name             = xdg_output_name,
	description      = xdg_output_description,
}
g_icon_manager_listener := Xdg_Toplevel_Icon_Manager_Listener {
	icon_size = icon_manager_size,
	done      = icon_manager_done,
}

g_libdecor_interface := Libdecor_Interface {
	error = libdecor_error,
}
g_libdecor_frame_interface := Libdecor_Frame_Interface {
	configure     = libdecor_frame_configure,
	close         = libdecor_frame_close,
	commit        = libdecor_frame_commit_cb,
	dismiss_popup = libdecor_frame_dismiss_popup,
}

// ---------------------------------------------------------------------------
// Small helpers
// ---------------------------------------------------------------------------

@(private = "file")
wl_fixed_to_f32 :: proc(v: i32) -> f32 {return f32(v) / 256.0}

@(private = "file")
wl_monitor_by_output :: proc(output: ^Wl_Output) -> ^Wayland_Output {
	for o in info.platform.wl_outputs {
		if o.proxy == output {return o}
	}
	return nil
}

@(private = "file")
wl_window_by_surface :: proc(surface: ^Wl_Surface) -> ^Window {
	return info.platform.wl_windows[surface]
}

@(private = "file")
wl_apply_activated :: proc(win: ^Window, activated: bool) {
	if win == nil {return}
	p := &info.platform
	ws := &win.src
	changed := ws.wl_activated != activated
	ws.wl_activated = activated
	if activated {
		p.wl_focus_window = win
	} else if p.wl_focus_window == win {
		p.wl_focus_window = nil
	}
	if changed {window_focus_callback(win, activated)}
}

@(private = "file")
wl_pipe_cloexec :: proc(fds: ^[2]posix.FD) -> bool {
	lfds: [2]linux.Fd
	if linux.pipe2(&lfds, {.CLOEXEC}) != .NONE {return false}
	fds[0] = posix.FD(lfds[0])
	fds[1] = posix.FD(lfds[1])
	return true
}

@(private = "file")
wl_scale_int :: proc(win: ^Window) -> i32 {
	if win == nil {return 1}
	s := win.src.wl_scale
	if s <= 0 {return 1}
	return s
}

@(private = "file")
wl_premultiply_bgra :: proc(row: []u8) {
	for i := 0; i + 3 < len(row); i += 4 {
		a := u32(row[i + 3])
		if a == 255 {continue}
		row[i + 0] = u8(u32(row[i + 0]) * a / 255)
		row[i + 1] = u8(u32(row[i + 1]) * a / 255)
		row[i + 2] = u8(u32(row[i + 2]) * a / 255)
	}
}

@(private = "file")
wl_update_mods :: proc(win: ^Window) {
	win.internal.mod = {}
	s := info.platform.wl_xkb_state
	if s == nil {return}
	if xkb_state_mod_name_is_active(s, "Shift", XKB_STATE_MODS_EFFECTIVE) !=
	   0 {win.internal.mod += {.Shift}}
	if xkb_state_mod_name_is_active(s, "Control", XKB_STATE_MODS_EFFECTIVE) !=
	   0 {win.internal.mod += {.Control}}
	if xkb_state_mod_name_is_active(s, "Mod1", XKB_STATE_MODS_EFFECTIVE) !=
	   0 {win.internal.mod += {.Alt}}
	if xkb_state_mod_name_is_active(s, "Mod2", XKB_STATE_MODS_EFFECTIVE) !=
	   0 {win.internal.mod += {.NumLock}}
	if xkb_state_mod_name_is_active(s, "Lock", XKB_STATE_MODS_EFFECTIVE) !=
	   0 {win.internal.mod += {.CapsLock}}
	if xkb_state_mod_name_is_active(s, "Mod4", XKB_STATE_MODS_EFFECTIVE) !=
	   0 {win.internal.mod += {.Super}}
	if xkb_state_mod_name_is_active(s, "Mod5", XKB_STATE_MODS_EFFECTIVE) !=
	   0 {win.internal.mod += {.ScrollLock}}
}

@(private = "file")
wl_time_ns :: proc() -> u64 {
	ts: posix.timespec
	posix.clock_gettime(.MONOTONIC, &ts)
	return u64(ts.tv_sec) * 1_000_000_000 + u64(ts.tv_nsec)
}

// Flush outgoing requests.
// On a full socket buffer, dispatch pending events so the compositor can make progress.
@(private = "file")
wl_flush :: proc(d: ^Wl_Display) {
	for wl_display_flush(d) == -1 {
		if posix.errno() != .EAGAIN {return}
		if wl_dispatch_pending(d) == -1 {return}
	}
}

// Returns true (and reports once) when the Wayland connection has failed.
@(private = "file")
wl_check_display_error :: proc(d: ^Wl_Display) -> bool {
	if d == nil {return true}
	err := wl_display_get_error(d)
	if err == 0 {return false}
	p := &info.platform
	if !p.wl_error_reported {
		p.wl_error_reported = true
		iface: ^Wl_Interface
		id: u32
		code := wl_display_get_protocol_error(d, &iface, &id)
		name := "?"
		if iface != nil && iface.name != nil {name = string(iface.name)}
		fmt.eprintln(
			"wind: Wayland connection error:",
			err,
			"protocol code:",
			code,
			"interface:",
			name,
			"id:",
			id,
		)
		debug_report(.Error, .Wayland, "Wayland display connection error")
		if p.wl_windows != nil {
			pairs := make([dynamic]Wl_Window_Pair, context.temp_allocator)
			for surf, w in p.wl_windows {append(&pairs, Wl_Window_Pair{surf, w})}
			for pr in pairs {
				if p.wl_windows[pr.surface] == pr.win {window_close_callback(pr.win)}
			}
		}
	}
	return true
}

@(private = "file")
wl_dispatch_pending :: proc(d: ^Wl_Display) -> i32 {
	p := &info.platform
	p.wl_saved_context = context
	was := p.wl_dispatching
	p.wl_dispatching = true
	result := wl_display_dispatch_pending(d)
	p.wl_dispatching = was
	return result
}

@(private = "file")
wl_roundtrip :: proc(d: ^Wl_Display) -> i32 {
	p := &info.platform
	p.wl_saved_context = context
	was := p.wl_dispatching
	p.wl_dispatching = true
	result := wl_display_roundtrip(d)
	p.wl_dispatching = was
	return result
}

// Creates an anonymous shared-memory buffer plus a wl_buffer for it.
@(private = "file")
wl_create_buffer :: proc(
	w, h: i32,
	format: u32,
) -> (
	buffer: ^Wl_Buffer,
	data: [^]u8,
	size: uint,
) {
	p := &info.platform
	if p.wl_shm == nil || w <= 0 || h <= 0 {return}
	stride := w * 4
	size = uint(stride * h)
	fd, err := linux.memfd_create("wind-wl-shm", {.CLOEXEC})
	if err != nil {return}
	defer posix.close(posix.FD(fd))
	if posix.ftruncate(posix.FD(fd), posix.off_t(size)) != .OK {return}
	ptr := posix.mmap(nil, c.size_t(size), {.READ, .WRITE}, {.SHARED}, posix.FD(fd), 0)
	if ptr == nil || ptr == posix.MAP_FAILED {return}
	pool := wl_shm_create_pool(p.wl_shm, i32(fd), i32(size))
	if pool == nil {
		posix.munmap(ptr, c.size_t(size))
		return
	}
	buffer = wl_shm_pool_create_buffer(pool, 0, w, h, stride, format)
	wl_shm_pool_destroy(pool)
	if buffer == nil {
		posix.munmap(ptr, c.size_t(size))
		return
	}
	data = ([^]u8)(ptr)
	return
}

@(private = "file")
wl_destroy_buffer :: proc(buffer: ^Wl_Buffer, data: [^]u8, size: uint) {
	if buffer != nil {wl_buffer_destroy(buffer)}
	if data != nil {posix.munmap(rawptr(data), c.size_t(size))}
}

@(private = "file")
wl_buf_ptr :: proc(ws: ^Wayland_Window, idx: bool) -> ^Wl_Buffer {
	return idx ? ws.wl_buffer_b : ws.wl_buffer
}

@(private = "file")
wl_buf_data :: proc(ws: ^Wayland_Window, idx: bool) -> [^]u8 {
	return idx ? ws.wl_buffer_b_data : ws.wl_buffer_data
}

@(private = "file")
wl_buf_size :: proc(ws: ^Wayland_Window, idx: bool) -> uint {
	return idx ? ws.wl_buffer_b_size : ws.wl_buffer_size
}

@(private = "file")
wl_create_window_buffer :: proc(win: ^Window, idx: bool, bw, bh: i32) -> bool {
	ws := &win.src
	buf, data, size := wl_create_buffer(bw, bh, WL_SHM_FORMAT_ARGB8888)
	if buf == nil {return false}
	ws.wl_slots[idx ? 1 : 0] = {win = win, index = idx ? 1 : 0}
	wl_proxy_add_listener(
		as_proxy(buf),
		rawptr(&g_buffer_listener),
		rawptr(&ws.wl_slots[idx ? 1 : 0]),
	)
	// Paint an opaque dark background so the surface is visibly mapped.
	for i := 0; i < int(bw * bh); i += 1 {
		data[i * 4 + 0] = 32
		data[i * 4 + 1] = 32
		data[i * 4 + 2] = 32
		data[i * 4 + 3] = 255
	}
	if idx {
		ws.wl_buffer_b, ws.wl_buffer_b_data, ws.wl_buffer_b_size = buf, data, size
	} else {
		ws.wl_buffer, ws.wl_buffer_data, ws.wl_buffer_size = buf, data, size
	}
	ws.wl_released[idx ? 1 : 0] = true
	return true
}

@(private = "file")
wl_destroy_window_buffer :: proc(win: ^Window, idx: bool) {
	ws := &win.src
	if idx {
		if ws.wl_buffer_b != nil {
			wl_destroy_buffer(ws.wl_buffer_b, ws.wl_buffer_b_data, ws.wl_buffer_b_size)
			ws.wl_buffer_b = nil
			ws.wl_buffer_b_data = nil
			ws.wl_buffer_b_size = 0
		}
	} else if ws.wl_buffer != nil {
		wl_destroy_buffer(ws.wl_buffer, ws.wl_buffer_data, ws.wl_buffer_size)
		ws.wl_buffer = nil
		ws.wl_buffer_data = nil
		ws.wl_buffer_size = 0
	}
	ws.wl_released[idx ? 1 : 0] = true
}

@(private = "file")
wl_ensure_window_buffer :: proc(win: ^Window, w, h: i32) {
	ws := &win.src
	if w <= 0 || h <= 0 {return}
	scale := wl_scale_int(win)
	bw, bh := w * scale, h * scale
	if ws.wl_buffer != nil && ws.wl_buffer_w == bw && ws.wl_buffer_h == bh {return}
	wl_destroy_window_buffer(win, false)
	wl_destroy_window_buffer(win, true)
	ws.wl_active_b = false
	ws.wl_pending_commit = false
	ws.wl_buffer_w, ws.wl_buffer_h = bw, bh
	if !wl_create_window_buffer(win, false, bw, bh) {
		ws.wl_buffer_w, ws.wl_buffer_h = 0, 0
	}
}

@(private = "file")
wl_acquire_write_buffer :: proc(win: ^Window) -> (data: [^]u8, idx: bool, ok: bool) {
	ws := &win.src
	act := ws.wl_active_b
	if wl_buf_ptr(ws, act) != nil && ws.wl_released[act ? 1 : 0] {
		return wl_buf_data(ws, act), act, true
	}
	other := !act
	if wl_buf_ptr(ws, other) != nil && ws.wl_released[other ? 1 : 0] {
		return wl_buf_data(ws, other), other, true
	}
	if wl_buf_ptr(ws, other) == nil && ws.wl_buffer_w > 0 {
		if wl_create_window_buffer(win, other, ws.wl_buffer_w, ws.wl_buffer_h) {
			return wl_buf_data(ws, other), other, true
		}
	}
	return nil, act, false
}

@(private = "file")
wl_ack_pending_configure :: proc(win: ^Window) {
	if win == nil {return}
	ws := &win.src
	if !ws.wl_ack_pending {return}
	ws.wl_ack_pending = false
	serial := ws.wl_ack_serial
	ws.wl_ack_serial = 0
	if serial != 0 && ws.wl_xdg_surface != nil {
		xdg_surface_ack_configure(ws.wl_xdg_surface, serial)
	}
}

@(private = "file")
wl_flush_pending_acks :: proc() {
	if !WL_ADVANCED_SMOOTH_RESIZE {return}
	for _, w in info.platform.wl_windows {
		wl_ack_pending_configure(w)
	}
}

@(private = "file")
wl_commit_swb :: proc(win: ^Window, idx: bool) -> bool {
	ws := &win.src
	buf := wl_buf_ptr(ws, idx)
	if ws.wl_surface == nil || buf == nil {return false}
	if ws.wl_frame_pending || !ws.wl_released[idx ? 1 : 0] {
		ws.wl_pending_commit = true
		ws.wl_pending_idx = idx
		return false
	}
	scale := wl_scale_int(win)
	wl_surface_set_buffer_scale(ws.wl_surface, scale)
	wl_surface_attach(ws.wl_surface, buf, 0, 0)
	lw := ws.wl_buffer_w / scale
	lh := ws.wl_buffer_h / scale
	wl_surface_damage(ws.wl_surface, 0, 0, min(win.w, lw), min(win.h, lh))
	wl_ack_pending_configure(win)
	wl_surface_commit(ws.wl_surface)
	ws.wl_released[idx ? 1 : 0] = false
	ws.wl_active_b = idx
	ws.wl_hidden = false
	ws.wl_mapped = true
	cb := wl_surface_frame(ws.wl_surface)
	if cb != nil {
		wl_proxy_add_listener(as_proxy(cb), rawptr(&g_callback_listener), rawptr(win))
		ws.wl_frame_pending = true
	}
	return true
}

@(private = "file")
wl_window_commit_buffer :: proc(win: ^Window) {
	ws := &win.src
	if ws.wl_surface == nil || wl_buf_ptr(ws, ws.wl_active_b) == nil {return}
	wl_commit_swb(win, ws.wl_active_b)
}

@(private = "file")
wl_apply_scale :: proc(win: ^Window) {
	ws := &win.src
	if ws.wl_surface == nil {return}
	scale := wl_scale_int(win)
	if ew := wl_win_egl_window(win); ew != nil {
		wl_egl_window_resize(ew, win.w * scale, win.h * scale, 0, 0)
		return
	}
	if ws.gl_context != nil || ws.wl_expect_gl {return}
	wl_ensure_window_buffer(win, win.w, win.h)
	if ws.wl_mapped && !ws.wl_hidden {wl_window_commit_buffer(win)}
}

@(private = "file")
wl_set_scale :: proc(win: ^Window, int_scale_in: i32, frac: f32) {
	ws := &win.src
	int_scale := max(int_scale_in, 1)
	change_int := int_scale != ws.wl_scale
	change_frac := frac > 0 && frac != ws.wl_scale_f
	if !change_int && !change_frac {return}
	ws.wl_scale = int_scale
	if frac > 0 {ws.wl_scale_f = frac}
	if change_frac || change_int {
		sx := ws.wl_scale_f > 0 ? ws.wl_scale_f : f32(int_scale)
		scale_updated_callback(win, sx, sx)
	}
	wl_apply_scale(win)
}

@(private = "file")
buffer_release :: proc "c" (data: rawptr, buffer: ^Wl_Buffer) {
	context = info.platform.wl_saved_context
	slot := (^Wl_Buffer_Slot)(data)
	if slot == nil || slot.win == nil {return}
	win := slot.win
	ws := &win.src
	ws.wl_released[slot.index] = true
	if ws.wl_pending_commit && ws.wl_pending_idx == (slot.index != 0) && !ws.wl_frame_pending {
		ws.wl_pending_commit = false
		wl_commit_swb(win, ws.wl_pending_idx)
	}
}

@(private = "file")
frame_callback_done :: proc "c" (data: rawptr, callback: ^Wl_Callback, time: u32) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil {return}
	ws := &win.src
	ws.wl_frame_pending = false
	if ws.wl_pending_commit && ws.wl_released[ws.wl_pending_idx ? 1 : 0] {
		ws.wl_pending_commit = false
		wl_commit_swb(win, ws.wl_pending_idx)
	}
}

@(private = "file")
surface_enter :: proc "c" (data: rawptr, surface: ^Wl_Surface, output: ^Wl_Output) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil {return}
	ws := &win.src
	ws.wl_output = output
	if ws.wl_pref_scale <= 0 && ws.wl_frac_scale == 0 && output != nil {
		if o := wl_monitor_by_output(output); o != nil && o.scale > 0 {
			wl_set_scale(win, o.scale, f32(o.scale))
		}
	}
}

@(private = "file")
surface_leave :: proc "c" (data: rawptr, surface: ^Wl_Surface, output: ^Wl_Output) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil {return}
	if win.src.wl_output == output {win.src.wl_output = nil}
}

@(private = "file")
surface_preferred_scale :: proc "c" (data: rawptr, surface: ^Wl_Surface, factor: i32) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil || factor <= 0 {return}
	win.src.wl_pref_scale = factor
	frac := win.src.wl_scale_f
	wl_set_scale(win, factor, frac)
}

@(private = "file")
surface_preferred_transform :: proc "c" (data: rawptr, surface: ^Wl_Surface, transform: u32) {}

@(private = "file")
fractional_preferred_scale :: proc "c" (data: rawptr, obj: ^Wp_Fractional_Scale_V1, scale: u32) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil || scale == 0 {return}
	ws := &win.src
	ws.wl_frac_scale = scale
	int_scale := ws.wl_pref_scale
	if int_scale <= 0 {int_scale = i32((scale + 60) / 120)}
	if int_scale <= 0 {int_scale = 1}
	wl_set_scale(win, int_scale, f32(scale) / 120.0)
}

// ---------------------------------------------------------------------------
// Registry / global listeners
// ---------------------------------------------------------------------------

@(private = "file")
wl_track_global :: proc(name: u32, kind: Global_Kind) {
	p := &info.platform
	for e in p.wl_globals {
		if e.name == name {return}
	}
	append(&p.wl_globals, Wl_Global_Entry{name = name, kind = kind})
}

@(private = "file")
wl_untrack_global :: proc(name: u32) -> (kind: Global_Kind, found: bool) {
	p := &info.platform
	for i in 0 ..< len(p.wl_globals) {
		if p.wl_globals[i].name == name {
			kind = p.wl_globals[i].kind
			ordered_remove(&p.wl_globals, i)
			return kind, true
		}
	}
	return .Compositor, false
}

@(private = "file")
wl_ensure_tablet_seat :: proc() {
	p := &info.platform
	if p.wl_tablet_manager == nil || p.wl_seat == nil || p.wl_tablet_seat != nil {return}
	p.wl_tablet_seat = zwp_tablet_manager_get_tablet_seat(p.wl_tablet_manager, p.wl_seat)
	if p.wl_tablet_seat != nil {
		wl_proxy_add_listener(as_proxy(p.wl_tablet_seat), rawptr(&g_tablet_seat_listener), nil)
	}
}

@(private = "file")
wl_ensure_data_device :: proc() {
	p := &info.platform
	if p.wl_data_device != nil || p.wl_seat == nil || p.wl_data_device_manager == nil {return}
	p.wl_data_device = wl_data_device_manager_get_data_device(p.wl_data_device_manager, p.wl_seat)
	if p.wl_data_device != nil {
		wl_proxy_add_listener(as_proxy(p.wl_data_device), rawptr(&g_data_device_listener), nil)
	}
}

@(private = "file")
wl_clear_seat_objects :: proc() {
	p := &info.platform
	if p.wl_relative_pointer != nil {
		zwp_relative_pointer_destroy(p.wl_relative_pointer)
		p.wl_relative_pointer = nil
		p.wl_relative_win = nil
	}
	if p.wl_touch != nil {wl_proxy_destroy(as_proxy(p.wl_touch)); p.wl_touch = nil}
	if p.wl_data_device != nil {wl_proxy_destroy(as_proxy(p.wl_data_device)); p.wl_data_device = nil}
	if p.wl_pointer != nil {wl_proxy_destroy(as_proxy(p.wl_pointer)); p.wl_pointer = nil}
	if p.wl_keyboard != nil {
		if p.wl_focus_window != nil {window_focus_callback(p.wl_focus_window, false)}
		wl_proxy_destroy(as_proxy(p.wl_keyboard))
		p.wl_keyboard = nil
		reset_key()
	}
	p.wl_pointer_inside = nil
	p.wl_axis_cont = {}
	p.wl_axis_disc = {}
	clear(&p.wl_touches)
	wl_pen_destroy_seat_objects()
}

@(private = "file")
wl_remove_output :: proc(out: ^Wayland_Output) {
	p := &info.platform
	for i in 0 ..< len(p.wl_outputs) {
		if p.wl_outputs[i] == out {ordered_remove(&p.wl_outputs, i); break}
	}
	for _, win in p.wl_windows {
		if win.src.wl_output == out.proxy {win.src.wl_output = nil}
	}
	if out.xdg_output != nil {zxdg_output_destroy(out.xdg_output); out.xdg_output = nil}
	if out.proxy != nil {wl_output_release(out.proxy); out.proxy = nil}
	free(out)
	wl_poll_monitors()
}

@(private = "file")
registry_global :: proc "c" (
	data: rawptr,
	registry: ^Wl_Registry,
	name: u32,
	interface: cstring,
	version: u32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	iface := string(interface)
	switch iface {
	case "wl_compositor":
		p.wl_compositor = (^Wl_Compositor)(
			wl_registry_bind(registry, name, &wl_compositor_interface, min(version, 6)),
		)
		wl_track_global(name, .Compositor)
	case "wl_shm":
		p.wl_shm = (^Wl_Shm)(
			wl_registry_bind(registry, name, &wl_shm_interface, min(version, 1)),
		)
		wl_proxy_add_listener(as_proxy(p.wl_shm), rawptr(&g_shm_listener), nil)
		wl_track_global(name, .Shm)
	case "wl_seat":
		if p.wl_seat != nil {
			wl_clear_seat_objects()
			wl_proxy_destroy(as_proxy(p.wl_seat))
			p.wl_seat = nil
		}
		p.wl_seat_name = name
		p.wl_seat = (^Wl_Seat)(
			wl_registry_bind(registry, name, &wl_seat_interface, min(version, 8)),
		)
		wl_proxy_add_listener(as_proxy(p.wl_seat), rawptr(&g_seat_listener), nil)
		wl_track_global(name, .Seat)
		wl_ensure_data_device()
		wl_ensure_tablet_seat()
	case "wl_output":
		out := new(Wayland_Output)
		out.registry_name = name
		out.proxy = (^Wl_Output)(
			wl_registry_bind(registry, name, &wl_output_interface, min(version, 4)),
		)
		out.scale = 1
		append(&p.wl_outputs, out)
		wl_proxy_add_listener(as_proxy(out.proxy), rawptr(&g_output_listener), rawptr(out))
		wl_track_global(name, .Output)
		if p.wl_xdg_output_manager != nil {wl_setup_xdg_output(out)}
		wl_poll_monitors()
	case "xdg_wm_base":
		p.wl_xdg_wm_base = (^Xdg_Wm_Base)(
			wl_registry_bind(registry, name, &Xdg_Wm_Base_Interface, min(version, 7)),
		)
		wl_proxy_add_listener(as_proxy(p.wl_xdg_wm_base), rawptr(&g_wm_base_listener), nil)
		wl_track_global(name, .Xdg_Wm_Base)
	case "zxdg_decoration_manager_v1":
		p.wl_decoration_manager = (^Zxdg_Decoration_Manager)(
			wl_registry_bind(registry, name, &Zxdg_Decoration_Manager_Interface, 1),
		)
		wl_track_global(name, .Decoration_Manager)
	case "wl_data_device_manager":
		p.wl_data_device_manager = (^Wl_Data_Device_Manager)(
			wl_registry_bind(registry, name, &wl_data_device_manager_interface, 1),
		)
		wl_track_global(name, .Data_Device_Manager)
		wl_ensure_data_device()
	case "zwp_pointer_constraints_v1":
		p.wl_pointer_constraints = (^Zwp_Pointer_Constraints_V1)(
			wl_registry_bind(registry, name, &Zwp_Pointer_Constraints_V1_Interface, 1),
		)
		wl_track_global(name, .Pointer_Constraints)
	case "zwp_relative_pointer_manager_v1":
		p.wl_relative_pointer_manager = (^Zwp_Relative_Pointer_Manager_V1)(
			wl_registry_bind(registry, name, &Zwp_Relative_Pointer_Manager_V1_Interface, 1),
		)
		wl_track_global(name, .Relative_Pointer_Manager)
	case "wp_pointer_warp_v1":
		p.wl_pointer_warp = (^Wp_Pointer_Warp_V1)(
			wl_registry_bind(registry, name, &Wp_Pointer_Warp_V1_Interface, 1),
		)
		wl_track_global(name, .Pointer_Warp)
	case "wp_fractional_scale_manager_v1":
		p.wl_fractional_manager = (^Wp_Fractional_Scale_Manager_V1)(
			wl_registry_bind(registry, name, &Wp_Fractional_Scale_Manager_V1_Interface, 1),
		)
		wl_track_global(name, .Fractional_Scale_Manager)
	case "xdg_activation_v1":
		p.wl_activation = (^Xdg_Activation_V1)(
			wl_registry_bind(registry, name, &Xdg_Activation_V1_Interface, 1),
		)
		wl_track_global(name, .Activation)
	case "xdg_toplevel_icon_manager_v1":
		p.wl_icon_manager = (^Xdg_Toplevel_Icon_Manager_V1)(
			wl_registry_bind(registry, name, &Xdg_Toplevel_Icon_Manager_V1_Interface, 1),
		)
		wl_proxy_add_listener(
			as_proxy(p.wl_icon_manager),
			rawptr(&g_icon_manager_listener),
			nil,
		)
		wl_track_global(name, .Icon_Manager)
	case "zwp_tablet_manager_v2":
		p.wl_tablet_manager = (^Zwp_Tablet_Manager_V2)(
			wl_registry_bind(registry, name, &Zwp_Tablet_Manager_V2_Interface, min(version, 2)),
		)
		wl_track_global(name, .Tablet_Manager)
		wl_ensure_tablet_seat()
	case "zxdg_output_manager_v1":
		p.wl_xdg_output_manager = (^Zxdg_Output_Manager_V1)(
			wl_registry_bind(
				registry,
				name,
				&Zxdg_Output_Manager_V1_Interface,
				min(version, 3),
			),
		)
		wl_track_global(name, .Xdg_Output_Manager)
		for o in p.wl_outputs {wl_setup_xdg_output(o)}
	case:
	}
}

@(private = "file")
registry_global_remove :: proc "c" (data: rawptr, registry: ^Wl_Registry, name: u32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	kind, found := wl_untrack_global(name)
	if !found {
		for o in p.wl_outputs {
			if o.registry_name == name {wl_remove_output(o); return}
		}
		return
	}
	switch kind {
	case .Output:
		for o in p.wl_outputs {
			if o.registry_name == name {wl_remove_output(o); return}
		}
	case .Seat:
		wl_clear_seat_objects()
		if p.wl_seat != nil {wl_proxy_destroy(as_proxy(p.wl_seat)); p.wl_seat = nil}
		p.wl_seat_name = 0
	case .Compositor:
		p.wl_compositor = nil
	case .Shm:
		p.wl_shm = nil
	case .Xdg_Wm_Base:
		p.wl_xdg_wm_base = nil
	case .Decoration_Manager:
		p.wl_decoration_manager = nil
	case .Data_Device_Manager:
		p.wl_data_device_manager = nil
	case .Pointer_Constraints:
		p.wl_pointer_constraints = nil
	case .Relative_Pointer_Manager:
		p.wl_relative_pointer_manager = nil
	case .Pointer_Warp:
		p.wl_pointer_warp = nil
	case .Activation:
		p.wl_activation = nil
	case .Icon_Manager:
		p.wl_icon_manager = nil
	case .Xdg_Output_Manager:
		p.wl_xdg_output_manager = nil
	case .Fractional_Scale_Manager:
		p.wl_fractional_manager = nil
	case .Tablet_Manager:
		wl_pen_destroy_seat_objects()
		p.wl_tablet_manager = nil
	}
	debug_report(.Warning, .Wayland, "Wayland global removed by compositor")
}

@(private = "file")
shm_format :: proc "c" (data: rawptr, shm: ^Wl_Shm, format: u32) {}

// ---------------------------------------------------------------------------
// Seat / input listeners
// ---------------------------------------------------------------------------

@(private = "file")
seat_capabilities :: proc "c" (data: rawptr, seat: ^Wl_Seat, capabilities: u32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if (capabilities & WL_SEAT_CAPABILITY_POINTER) != 0 && p.wl_pointer == nil {
		p.wl_pointer = wl_seat_get_pointer(seat)
		p.wl_pointer_version = wl_proxy_get_version(as_proxy(p.wl_pointer))
		wl_proxy_add_listener(as_proxy(p.wl_pointer), rawptr(&g_pointer_listener), nil)
	}
	if (capabilities & WL_SEAT_CAPABILITY_POINTER) == 0 && p.wl_pointer != nil {
		if p.wl_relative_pointer != nil {
			zwp_relative_pointer_destroy(p.wl_relative_pointer)
			p.wl_relative_pointer = nil
			p.wl_relative_win = nil
		}
		wl_proxy_destroy(as_proxy(p.wl_pointer))
		p.wl_pointer = nil
		p.wl_pointer_inside = nil
		p.wl_axis_cont = {}
		p.wl_axis_disc = {}
	}
	if (capabilities & WL_SEAT_CAPABILITY_KEYBOARD) != 0 && p.wl_keyboard == nil {
		p.wl_keyboard = wl_seat_get_keyboard(seat)
		wl_proxy_add_listener(as_proxy(p.wl_keyboard), rawptr(&g_keyboard_listener), nil)
	}
	if (capabilities & WL_SEAT_CAPABILITY_KEYBOARD) == 0 && p.wl_keyboard != nil {
		if p.wl_focus_window != nil {wl_apply_activated(p.wl_focus_window, false)}
		wl_proxy_destroy(as_proxy(p.wl_keyboard))
		p.wl_keyboard = nil
		reset_key()
	}
	if (capabilities & WL_SEAT_CAPABILITY_TOUCH) != 0 && p.wl_touch == nil {
		p.wl_touch = wl_seat_get_touch(seat)
		if p.wl_touch != nil {
			wl_proxy_add_listener(as_proxy(p.wl_touch), rawptr(&g_touch_listener), nil)
		}
	}
	if (capabilities & WL_SEAT_CAPABILITY_TOUCH) == 0 && p.wl_touch != nil {
		for t in p.wl_touches {
			if t.win != nil {touch_callback(t.win, t.id, t.x, t.y, 0, .Cancel)}
		}
		clear(&p.wl_touches)
		wl_proxy_destroy(as_proxy(p.wl_touch))
		p.wl_touch = nil
	}
	wl_ensure_data_device()
	wl_ensure_tablet_seat()
}

@(private = "file")
seat_name :: proc "c" (data: rawptr, seat: ^Wl_Seat, name: cstring) {}

@(private = "file")
pointer_enter :: proc "c" (
	data: rawptr,
	pointer: ^Wl_Pointer,
	serial: u32,
	surface: ^Wl_Surface,
	sx: i32,
	sy: i32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_pointer_serial = serial
	p.wl_enter_serial = serial
	p.wl_last_serial = serial
	p.wl_pointer_x, p.wl_pointer_y = wl_fixed_to_f32(sx), wl_fixed_to_f32(sy)
	win := wl_window_by_surface(surface)
	if win != nil {
		p.wl_pointer_inside = win
		mouse_notify_callback(win, i32(p.wl_pointer_x), i32(p.wl_pointer_y), true)
		if .HideMouse in win.internal.flags {
			wl_pointer_set_cursor(pointer, serial, nil, 0, 0)
		} else if win.internal.mouse != nil {
			wl_set_cursor(win, (^Wayland_Mouse)(uintptr(win.internal.mouse^)))
		} else {
			wl_apply_cursor(win)
		}
	}
}

@(private = "file")
pointer_leave :: proc "c" (
	data: rawptr,
	pointer: ^Wl_Pointer,
	serial: u32,
	surface: ^Wl_Surface,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	win := wl_window_by_surface(surface)
	if win != nil {mouse_notify_callback(win, i32(p.wl_pointer_x), i32(p.wl_pointer_y), false)}
	if p.wl_pointer_inside != nil &&
	   (surface == nil || p.wl_pointer_inside.src.wl_surface == surface) {
		p.wl_pointer_inside = nil
	}
	p.wl_axis_cont = {}
	p.wl_axis_disc = {}
}

@(private = "file")
pointer_motion :: proc "c" (data: rawptr, pointer: ^Wl_Pointer, time: u32, sx: i32, sy: i32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_pointer_x, p.wl_pointer_y = wl_fixed_to_f32(sx), wl_fixed_to_f32(sy)
	win := p.wl_pointer_inside
	if win == nil {return}
	mouse_motion_callback(win, i32(p.wl_pointer_x), i32(p.wl_pointer_y))
}

@(private = "file")
pointer_button :: proc "c" (
	data: rawptr,
	pointer: ^Wl_Pointer,
	serial: u32,
	time: u32,
	button: u32,
	state: u32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_last_serial = serial
	win := p.wl_pointer_inside
	if win == nil {return}
	pressed := state == WL_POINTER_BUTTON_STATE_PRESSED
	value: Mouse_Button
	switch button {
	case BTN_LEFT:
		value = .Left
	case BTN_MIDDLE:
		value = .Middle
	case BTN_RIGHT:
		value = .Right
	case BTN_SIDE:
		value = .Misc1
	case BTN_EXTRA:
		value = .Misc2
	case:
		value = .Misc3
	}
	mouse_button_callback(win, value, pressed)
}

@(private = "file")
wl_axis_flush :: proc(win: ^Window) {
	if win == nil {return}
	p := &info.platform
	dy: f32 = p.wl_axis_disc[0] != 0 ? -f32(p.wl_axis_disc[0]) : -p.wl_axis_cont[0] / 120.0
	dx: f32 = p.wl_axis_disc[1] != 0 ? f32(p.wl_axis_disc[1]) : p.wl_axis_cont[1] / 120.0
	p.wl_axis_cont = {}
	p.wl_axis_disc = {}
	if dx != 0 || dy != 0 {mouse_scroll_callback(win, dx, dy)}
}

@(private = "file")
wl_axis_add :: proc(axis: u32, value: i32) {
	p := &info.platform
	win := p.wl_pointer_inside
	if win == nil || axis > 1 {return}
	v := wl_fixed_to_f32(value)
	if p.wl_pointer_version >= 5 {
		p.wl_axis_cont[axis] += v
		return
	}
	if axis == 0 {
		mouse_scroll_callback(win, 0, -v / 120.0)
	} else {
		mouse_scroll_callback(win, v / 120.0, 0)
	}
}

@(private = "file")
pointer_axis :: proc "c" (
	data: rawptr,
	pointer: ^Wl_Pointer,
	time: u32,
	axis: u32,
	value: i32,
) {
	context = info.platform.wl_saved_context
	wl_axis_add(axis, value)
}

@(private = "file")
pointer_axis_value :: proc "c" (
	data: rawptr,
	pointer: ^Wl_Pointer,
	axis: u32,
	value: i32,
) {
	context = info.platform.wl_saved_context
	wl_axis_add(axis, value)
}

@(private = "file")
pointer_frame :: proc "c" (data: rawptr, pointer: ^Wl_Pointer) {
	context = info.platform.wl_saved_context
	wl_axis_flush(info.platform.wl_pointer_inside)
}
@(private = "file")
pointer_axis_source :: proc "c" (data: rawptr, pointer: ^Wl_Pointer, source: u32) {
	context = info.platform.wl_saved_context
	info.platform.wl_axis_src = {source, source}
}
@(private = "file")
pointer_axis_stop :: proc "c" (data: rawptr, pointer: ^Wl_Pointer, time: u32, axis: u32) {
	context = info.platform.wl_saved_context
	if axis <= 1 {info.platform.wl_axis_cont[axis] = 0}
}
@(private = "file")
pointer_axis_discrete :: proc "c" (
	data: rawptr,
	pointer: ^Wl_Pointer,
	axis: u32,
	discrete: i32,
) {
	context = info.platform.wl_saved_context
	if axis <= 1 {info.platform.wl_axis_disc[axis] += discrete}
}

// ---------------------------------------------------------------------------
// Touch listeners
// ---------------------------------------------------------------------------

@(private = "file")
wl_touch_find :: proc(id: i32) -> int {
	p := &info.platform
	for i in 0 ..< len(p.wl_touches) {
		if p.wl_touches[i].id == u32(id) {return i}
	}
	return -1
}

@(private = "file")
touch_down :: proc "c" (
	data: rawptr,
	touch: ^Wl_Touch,
	serial: u32,
	time: u32,
	surface: ^Wl_Surface,
	id: i32,
	x: i32,
	y: i32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	win := wl_window_by_surface(surface)
	if win == nil {return}
	xi, yi := i32(wl_fixed_to_f32(x)), i32(wl_fixed_to_f32(y))
	if idx := wl_touch_find(id); idx >= 0 {
		p.wl_touches[idx] = {id = u32(id), win = win, x = xi, y = yi}
	} else {
		append(&p.wl_touches, Touch_Track{id = u32(id), win = win, x = xi, y = yi})
	}
	touch_callback(win, u32(id), xi, yi, 1, .Down)
}

@(private = "file")
touch_up :: proc "c" (data: rawptr, touch: ^Wl_Touch, serial: u32, time: u32, id: i32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_touch_find(id)
	if idx < 0 {return}
	t := p.wl_touches[idx]
	ordered_remove(&p.wl_touches, idx)
	if t.win != nil {touch_callback(t.win, t.id, t.x, t.y, 0, .Up)}
}

@(private = "file")
touch_motion :: proc "c" (data: rawptr, touch: ^Wl_Touch, time: u32, id: i32, x: i32, y: i32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_touch_find(id)
	if idx < 0 {return}
	xi, yi := i32(wl_fixed_to_f32(x)), i32(wl_fixed_to_f32(y))
	p.wl_touches[idx].x, p.wl_touches[idx].y = xi, yi
	win := p.wl_touches[idx].win
	if win != nil {touch_callback(win, u32(id), xi, yi, 1, .Move)}
}

@(private = "file")
touch_frame :: proc "c" (data: rawptr, touch: ^Wl_Touch) {}

@(private = "file")
touch_cancel :: proc "c" (data: rawptr, touch: ^Wl_Touch) {
	context = info.platform.wl_saved_context
	p := &info.platform
	for t in p.wl_touches {
		if t.win != nil {touch_callback(t.win, t.id, t.x, t.y, 0, .Cancel)}
	}
	clear(&p.wl_touches)
}

@(private = "file")
touch_shape :: proc "c" (data: rawptr, touch: ^Wl_Touch, id: i32, major: i32, minor: i32) {}

@(private = "file")
touch_orientation :: proc "c" (data: rawptr, touch: ^Wl_Touch, id: i32, orientation: i32) {}

// ---------------------------------------------------------------------------
// Tablet / pen listeners
// ---------------------------------------------------------------------------

@(private = "file")
wl_pen_find :: proc(obj: ^Zwp_Tablet_Tool_V2) -> int {
	p := &info.platform
	for i in 0 ..< len(p.wl_pens) {
		if p.wl_pens[i].obj == obj {return i}
	}
	return -1
}

@(private = "file")
wl_pen_track_for :: proc(obj: ^Zwp_Tablet_Tool_V2) -> int {
	p := &info.platform
	idx := wl_pen_find(obj)
	if idx >= 0 {return idx}
	if p.wl_pens == nil {p.wl_pens = make([dynamic]Pen_Track)}
	p.wl_pen_next_id += 1
	if p.wl_pen_next_id == 0 {p.wl_pen_next_id = 1}
	append(&p.wl_pens, Pen_Track{obj = obj, id = p.wl_pen_next_id, tool = .Pen})
	return len(p.wl_pens) - 1
}

@(private = "file")
wl_pen_effective_in :: proc(t: Pen_Track) -> bool {
	return t.in_proximity || (t.has_pending_in && t.pending_in)
}

@(private = "file")
wl_pen_send :: proc(t: Pen_Track, win: ^Window, down: bool, action: Pen_Action) {
	pen_callback(
		win,
		t.id,
		t.x,
		t.y,
		t.pressure,
		t.tilt_x,
		t.tilt_y,
		t.rotation,
		t.tool,
		down,
		action,
	)
}

@(private = "file")
wl_pen_snapshot_old :: proc(e: ^Pen_Track) {
	e.old_x = e.x
	e.old_y = e.y
	e.old_tilt_x = e.tilt_x
	e.old_tilt_y = e.tilt_y
	e.old_rotation = e.rotation
	e.has_old = true
}

@(private = "file")
wl_pen_old_payload :: proc(t: Pen_Track) -> Pen_Track {
	c := t
	c.x = t.old_x
	c.y = t.old_y
	c.tilt_x = t.old_tilt_x
	c.tilt_y = t.old_tilt_y
	c.rotation = t.old_rotation
	c.pressure = 0
	return c
}

@(private = "file")
wl_pen_emit_terminated :: proc(t: Pen_Track) {
	if t.win == nil || !t.in_proximity || t.suppressed {return}
	if !wl_window_alive(t.win) {return}
	c := t.has_old ? wl_pen_old_payload(t) : t
	c.pressure = 0
	if t.down {
		wl_pen_send(c, t.win, false, .Cancel)
		if !wl_window_alive(t.win) {return}
	}
	wl_pen_send(c, t.win, false, .Proximity_Out)
}

@(private = "file")
wl_pen_reset :: proc(e: ^Pen_Track) {
	e.win = nil
	e.pending_win = nil
	e.tablet = nil
	e.pending_tablet = nil
	e.in_proximity = false
	e.pending_in = false
	e.has_pending_in = false
	e.down = false
	e.pending_down = false
	e.has_pending_down = false
	e.x = 0
	e.y = 0
	e.pressure = 0
	e.tilt_x = 0
	e.tilt_y = 0
	e.rotation = 0
	e.dirty = false
	e.old_x = 0
	e.old_y = 0
	e.old_tilt_x = 0
	e.old_tilt_y = 0
	e.old_rotation = 0
	e.has_old = false
	e.flushing = false
}

@(private = "file")
wl_tablet_pad_find :: proc(pad: ^Zwp_Tablet_Pad_V2) -> int {
	p := &info.platform
	for i in 0 ..< len(p.wl_pads) {
		if p.wl_pads[i].pad == pad {return i}
	}
	return -1
}

@(private = "file")
wl_tablet_pad_destroy_at :: proc(idx: int) {
	p := &info.platform
	tr := p.wl_pads[idx]
	for g in tr.groups {
		for r in g.rings {
			if r != nil {zwp_tablet_pad_ring_destroy(r)}
		}
		for s in g.strips {
			if s != nil {zwp_tablet_pad_strip_destroy(s)}
		}
		for d in g.dials {
			if d != nil {zwp_tablet_pad_dial_destroy(d)}
		}
		if g.group != nil {zwp_tablet_pad_group_destroy(g.group)}
	}
	if tr.pad != nil {zwp_tablet_pad_destroy(tr.pad)}
	for g in tr.groups {
		delete(g.rings)
		delete(g.strips)
		delete(g.dials)
	}
	delete(tr.groups)
	ordered_remove(&p.wl_pads, idx)
}

@(private = "file")
wl_tablet_pads_destroy_all :: proc() {
	p := &info.platform
	for i := len(p.wl_pads) - 1; i >= 0; i -= 1 {
		wl_tablet_pad_destroy_at(i)
	}
}

@(private = "file")
wl_pen_destroy_seat_objects :: proc() {
	p := &info.platform
	if p.wl_pens != nil && len(p.wl_pens) > 0 {
		pens := make([dynamic]Pen_Track, context.temp_allocator)
		for t in p.wl_pens {append(&pens, t)}
		clear(&p.wl_pens)
		for t in pens {
			if wl_window_alive(t.win) {wl_pen_emit_terminated(t)}
		}
		for t in pens {
			if t.obj != nil {zwp_tablet_tool_destroy(t.obj)}
		}
	}
	wl_tablet_pads_destroy_all()
	if p.wl_tablets != nil {
		for tab in p.wl_tablets {
			if tab != nil {zwp_tablet_destroy(tab)}
		}
		clear(&p.wl_tablets)
	}
	if p.wl_tablet_seat != nil {
		zwp_tablet_seat_destroy(p.wl_tablet_seat)
		p.wl_tablet_seat = nil
	}
}

@(private = "file")
wl_pen_window_destroyed :: proc(win: ^Window) {
	p := &info.platform
	if win == nil || len(p.wl_pens) == 0 {return}
	snaps := make([dynamic]Pen_Track, context.temp_allocator)
	for t in p.wl_pens {
		if t.win == win || t.pending_win == win {append(&snaps, t)}
	}
	for snap in snaps {
		idx := wl_pen_find(snap.obj)
		if idx < 0 {continue}
		cur := p.wl_pens[idx]
		emitted_here := cur.in_proximity && cur.win == win
		pending_here := cur.has_pending_in && cur.pending_in && cur.pending_win == win
		flush_pending_here := cur.flushing && cur.pending_in && cur.pending_win == win
		flush_other_alive :=
			(cur.has_pending_in || cur.flushing) &&
			cur.pending_in &&
			cur.pending_win != nil &&
			cur.pending_win != win &&
			wl_window_alive(cur.pending_win)
		e := &p.wl_pens[idx]
		if emitted_here {
			e.win = nil
			e.in_proximity = false
			e.tablet = nil
		}
		if pending_here || flush_pending_here {
			e.pending_win = nil
			e.pending_in = false
			e.has_pending_in = false
			e.pending_tablet = nil
			e.pending_down = false
			e.has_pending_down = false
			if !e.in_proximity {e.down = false}
		}
		if !e.in_proximity && !e.has_pending_in && !flush_other_alive {
			e.down = false
			e.pending_down = false
			e.has_pending_down = false
			e.x = 0
			e.y = 0
			e.pressure = 0
			e.tilt_x = 0
			e.tilt_y = 0
			e.rotation = 0
			e.dirty = false
			e.has_old = false
		}
		if emitted_here {wl_pen_emit_terminated(cur)}
	}
}

@(private = "file")
wl_pen_flush_restore :: proc(
	obj: ^Zwp_Tablet_Tool_V2,
	snap_in_valid: bool,
	snap_in: bool,
	snap_win: ^Window,
	snap_tablet: ^Zwp_Tablet_V2,
	snap_down_valid: bool,
	snap_down: bool,
	snap_dirty: bool,
) {
	p := &info.platform
	idx := wl_pen_find(obj)
	if idx < 0 {return}
	e := &p.wl_pens[idx]
	if snap_in_valid {
		e.pending_in = snap_in
		e.pending_win = snap_win
		e.pending_tablet = snap_tablet
		e.has_pending_in = true
	}
	if snap_down_valid {
		e.pending_down = snap_down
		e.has_pending_down = true
	}
	e.dirty = snap_dirty || e.dirty
	e.flushing = false
}

@(private = "file")
wl_pen_flush_reset :: proc(obj: ^Zwp_Tablet_Tool_V2) {
	p := &info.platform
	idx := wl_pen_find(obj)
	if idx < 0 {return}
	wl_pen_reset(&p.wl_pens[idx])
}

@(private = "file")
wl_pen_frame_flush :: proc(obj: ^Zwp_Tablet_Tool_V2) {
	p := &info.platform
	idx := wl_pen_find(obj)
	if idx < 0 {return}
	t := p.wl_pens[idx]
	if t.suppressed {return}
	if !t.has_pending_in && !t.has_pending_down && !t.dirty {return}
	snap_in_valid := t.has_pending_in
	snap_in := t.pending_in
	snap_win := t.pending_win
	snap_tablet := t.pending_tablet
	snap_down_valid := t.has_pending_down
	snap_down := t.pending_down
	snap_dirty := t.dirty
	e := &p.wl_pens[idx]
	e.has_pending_in = false
	e.has_pending_down = false
	e.dirty = false
	e.flushing = true
	leaving := snap_in_valid && t.in_proximity && (!snap_in || snap_win != t.win)
	if leaving {
		old_win := t.win
		old_t := t.has_old ? wl_pen_old_payload(t) : t
		old_t.pressure = 0
		if t.down && snap_down_valid && !snap_down {
			e.down = false
			wl_pen_send(old_t, old_win, false, .Up)
			idx = wl_pen_find(obj)
			if idx < 0 {return}
			e = &p.wl_pens[idx]
			if e.win != old_win || !e.in_proximity {
				if snap_in_valid && snap_in && snap_win != nil && wl_window_alive(snap_win) {
					wl_pen_flush_restore(
						obj,
						snap_in_valid,
						snap_in,
						snap_win,
						snap_tablet,
						snap_down_valid,
						snap_down,
						snap_dirty,
					)
				} else {
					wl_pen_flush_reset(obj)
				}
				return
			}
		}
		out_down := e.down
		e.in_proximity = false
		e.win = nil
		e.tablet = nil
		if !snap_in {
			e.down = false
			e.x = 0
			e.y = 0
			e.pressure = 0
			e.tilt_x = 0
			e.tilt_y = 0
			e.rotation = 0
		}
		e.has_old = false
		wl_pen_send(old_t, old_win, out_down, .Proximity_Out)
		idx = wl_pen_find(obj)
		if idx < 0 {return}
		e = &p.wl_pens[idx]
		if snap_in && e.pending_win != snap_win {
			if e.has_pending_in {
				e.flushing = false
			} else {
				wl_pen_flush_reset(obj)
			}
			return
		}
	}
	if snap_in_valid && snap_in && !e.in_proximity {
		if snap_win == nil || !wl_window_alive(snap_win) {
			wl_pen_flush_reset(obj)
			return
		}
		if e.pending_win != snap_win {
			if e.has_pending_in {
				e.flushing = false
			} else {
				wl_pen_flush_reset(obj)
			}
			return
		}
		in_down := e.down
		e.win = snap_win
		e.in_proximity = true
		e.tablet = snap_tablet
		e.has_old = false
		wl_pen_send(t, snap_win, in_down, .Proximity_In)
		idx = wl_pen_find(obj)
		if idx < 0 {return}
		e = &p.wl_pens[idx]
		if e.win != snap_win || !e.in_proximity {
			if e.has_pending_in {
				e.flushing = false
			} else {
				wl_pen_flush_reset(obj)
			}
			return
		}
	}
	if snap_down_valid && e.in_proximity && snap_down != e.down {
		e.down = snap_down
		tip_t := t
		if !snap_down {tip_t.pressure = 0}
		wl_pen_send(tip_t, e.win, snap_down, snap_down ? Pen_Action.Down : Pen_Action.Up)
		idx = wl_pen_find(obj)
		if idx < 0 {return}
		e = &p.wl_pens[idx]
		if e.win == nil || !e.in_proximity {
			if e.has_pending_in {
				e.flushing = false
			} else {
				wl_pen_flush_reset(obj)
			}
			return
		}
	}
	if e.in_proximity && e.win != nil && snap_dirty {
		cur := p.wl_pens[idx]
		wl_pen_send(cur, cur.win, cur.down, .Move)
	}
	idx = wl_pen_find(obj)
	if idx >= 0 {p.wl_pens[idx].flushing = false}
}

@(private = "file")
tablet_seat_tablet_added :: proc "c" (
	data: rawptr,
	seat: ^Zwp_Tablet_Seat_V2,
	tablet: ^Zwp_Tablet_V2,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if tablet == nil {return}
	for t in p.wl_tablets {
		if t == tablet {return}
	}
	if p.wl_tablets == nil {p.wl_tablets = make([dynamic]^Zwp_Tablet_V2)}
	append(&p.wl_tablets, tablet)
	wl_proxy_add_listener(as_proxy(tablet), rawptr(&g_tablet_listener), nil)
}

@(private = "file")
tablet_seat_tool_added :: proc "c" (
	data: rawptr,
	seat: ^Zwp_Tablet_Seat_V2,
	tool: ^Zwp_Tablet_Tool_V2,
) {
	context = info.platform.wl_saved_context
	if tool == nil {return}
	_ = wl_pen_track_for(tool)
	wl_proxy_add_listener(as_proxy(tool), rawptr(&g_tablet_tool_listener), nil)
}

@(private = "file")
tablet_seat_pad_added :: proc "c" (
	data: rawptr,
	seat: ^Zwp_Tablet_Seat_V2,
	pad: ^Zwp_Tablet_Pad_V2,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if pad == nil {return}
	if wl_tablet_pad_find(pad) < 0 {
		if p.wl_pads == nil {p.wl_pads = make([dynamic]Tablet_Pad_Track)}
		append(&p.wl_pads, Tablet_Pad_Track{pad = pad, groups = make([dynamic]Tablet_Pad_Group_Track)})
	}
	wl_proxy_add_listener(as_proxy(pad), rawptr(&g_tablet_pad_listener), nil)
}

@(private = "file")
tablet_name :: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, name: cstring) {}

@(private = "file")
tablet_id :: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, vid: u32, pid: u32) {}

@(private = "file")
tablet_path :: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, path: cstring) {}

@(private = "file")
tablet_done :: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2) {}

@(private = "file")
tablet_bustype :: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2, bustype: u32) {}

@(private = "file")
tablet_removed :: proc "c" (data: rawptr, tablet: ^Zwp_Tablet_V2) {
	context = info.platform.wl_saved_context
	p := &info.platform
	for i in 0 ..< len(p.wl_tablets) {
		if p.wl_tablets[i] == tablet {ordered_remove(&p.wl_tablets, i); break}
	}
	snaps := make([dynamic]Pen_Track, context.temp_allocator)
	for t in p.wl_pens {
		if t.tablet == tablet || t.pending_tablet == tablet {append(&snaps, t)}
	}
	for snap in snaps {
		idx := wl_pen_find(snap.obj)
		if idx < 0 {continue}
		cur := p.wl_pens[idx]
		wl_pen_reset(&p.wl_pens[idx])
		if wl_window_alive(cur.win) {wl_pen_emit_terminated(cur)}
	}
	if tablet != nil {zwp_tablet_destroy(tablet)}
}

@(private = "file")
tablet_tool_type :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, tool_type: u32) {
	context = info.platform.wl_saved_context
	idx := wl_pen_track_for(tool)
	if idx < 0 {return}
	e := &info.platform.wl_pens[idx]
	switch tool_type {
	case ZWP_TABLET_TOOL_V2_TYPE_ERASER:
		e.tool = .Eraser
	case ZWP_TABLET_TOOL_V2_TYPE_BRUSH:
		e.tool = .Brush
	case ZWP_TABLET_TOOL_V2_TYPE_PENCIL:
		e.tool = .Pencil
	case ZWP_TABLET_TOOL_V2_TYPE_AIRBRUSH:
		e.tool = .Airbrush
	case ZWP_TABLET_TOOL_V2_TYPE_FINGER:
		e.tool = .Finger
	case ZWP_TABLET_TOOL_V2_TYPE_MOUSE, ZWP_TABLET_TOOL_V2_TYPE_LENS:
		e.tool = .Mouse
	case ZWP_TABLET_TOOL_V2_TYPE_PEN:
		e.tool = .Pen
	case:
		e.suppressed = true
	}
}

@(private = "file")
tablet_tool_hardware_serial :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	hi: u32,
	lo: u32,
) {}

@(private = "file")
tablet_tool_hardware_id_wacom :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	hi: u32,
	lo: u32,
) {}

@(private = "file")
tablet_tool_capability :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	capability: u32,
) {}

@(private = "file")
tablet_tool_done :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2) {}

@(private = "file")
tablet_tool_removed :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx >= 0 {
		t := p.wl_pens[idx]
		ordered_remove(&p.wl_pens, idx)
		wl_pen_emit_terminated(t)
	}
	if tool != nil {zwp_tablet_tool_destroy(tool)}
}

@(private = "file")
tablet_tool_proximity_in :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	serial: u32,
	tablet: ^Zwp_Tablet_V2,
	surface: ^Wl_Surface,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_track_for(tool)
	if idx < 0 {return}
	e := &p.wl_pens[idx]
	if e.suppressed {return}
	e.pending_tablet = tablet
	e.pending_win = wl_window_by_surface(surface)
	if e.in_proximity && e.pending_win != e.win {wl_pen_snapshot_old(e)}
	e.pending_in = e.pending_win != nil
	e.has_pending_in = true
	e.dirty = false
}

@(private = "file")
tablet_tool_proximity_out :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx < 0 {return}
	e := &p.wl_pens[idx]
	if e.suppressed {return}
	wl_pen_snapshot_old(e)
	e.pending_tablet = nil
	e.pending_win = nil
	e.pending_in = false
	e.has_pending_in = true
	e.dirty = false
}

@(private = "file")
tablet_tool_down :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, serial: u32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx < 0 {return}
	e := &p.wl_pens[idx]
	if e.suppressed {return}
	if !wl_pen_effective_in(p.wl_pens[idx]) {return}
	e.pending_down = true
	e.has_pending_down = true
}

@(private = "file")
tablet_tool_up :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx < 0 {return}
	e := &p.wl_pens[idx]
	if e.suppressed {return}
	if !wl_pen_effective_in(p.wl_pens[idx]) {return}
	e.pending_down = false
	e.has_pending_down = true
}

@(private = "file")
tablet_tool_motion :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, x: i32, y: i32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx < 0 {return}
	if p.wl_pens[idx].suppressed {return}
	if !wl_pen_effective_in(p.wl_pens[idx]) {return}
	xi, yi := i32(wl_fixed_to_f32(x)), i32(wl_fixed_to_f32(y))
	e := &p.wl_pens[idx]
	if e.x != xi || e.y != yi {e.dirty = true}
	e.x, e.y = xi, yi
}

@(private = "file")
tablet_tool_pressure :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, pressure: u32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx < 0 {return}
	if p.wl_pens[idx].suppressed {return}
	if !wl_pen_effective_in(p.wl_pens[idx]) {return}
	v := min(max(f32(pressure) / 65535.0, 0), 1)
	e := &p.wl_pens[idx]
	if e.pressure != v {e.dirty = true}
	e.pressure = v
}

@(private = "file")
tablet_tool_distance :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, distance: u32) {}

@(private = "file")
tablet_tool_tilt :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	tilt_x: i32,
	tilt_y: i32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx < 0 {return}
	if p.wl_pens[idx].suppressed {return}
	if !wl_pen_effective_in(p.wl_pens[idx]) {return}
	tx := min(max(wl_fixed_to_f32(tilt_x), -90), 90)
	ty := min(max(wl_fixed_to_f32(tilt_y), -90), 90)
	e := &p.wl_pens[idx]
	if e.tilt_x != tx || e.tilt_y != ty {e.dirty = true}
	e.tilt_x, e.tilt_y = tx, ty
}

@(private = "file")
tablet_tool_rotation :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	degrees: i32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	idx := wl_pen_find(tool)
	if idx < 0 {return}
	if p.wl_pens[idx].suppressed {return}
	if !wl_pen_effective_in(p.wl_pens[idx]) {return}
	r := wl_fixed_to_f32(degrees)
	r -= f32(i32(r / 360.0)) * 360.0
	for r < 0 {r += 360}
	for r >= 360 {r -= 360}
	e := &p.wl_pens[idx]
	if e.rotation != r {e.dirty = true}
	e.rotation = r
}

@(private = "file")
tablet_tool_slider :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, position: i32) {}

@(private = "file")
tablet_tool_wheel :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	degrees: i32,
	clicks: i32,
) {}

@(private = "file")
tablet_tool_button :: proc "c" (
	data: rawptr,
	tool: ^Zwp_Tablet_Tool_V2,
	serial: u32,
	button: u32,
	state: u32,
) {}

@(private = "file")
tablet_tool_frame :: proc "c" (data: rawptr, tool: ^Zwp_Tablet_Tool_V2, time: u32) {
	context = info.platform.wl_saved_context
	wl_pen_frame_flush(tool)
}

@(private = "file")
wl_tablet_pad_group_find :: proc(pad_idx: int, group: ^Zwp_Tablet_Pad_Group_V2) -> int {
	p := &info.platform
	for i in 0 ..< len(p.wl_pads[pad_idx].groups) {
		if p.wl_pads[pad_idx].groups[i].group == group {return i}
	}
	return -1
}

@(private = "file")
tablet_pad_group :: proc "c" (
	data: rawptr,
	pad: ^Zwp_Tablet_Pad_V2,
	group: ^Zwp_Tablet_Pad_Group_V2,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if pad == nil || group == nil {return}
	pidx := wl_tablet_pad_find(pad)
	if pidx < 0 {
		if p.wl_pads == nil {p.wl_pads = make([dynamic]Tablet_Pad_Track)}
		append(&p.wl_pads, Tablet_Pad_Track{pad = pad, groups = make([dynamic]Tablet_Pad_Group_Track)})
		pidx = len(p.wl_pads) - 1
	}
	if wl_tablet_pad_group_find(pidx, group) >= 0 {return}
	append(
		&p.wl_pads[pidx].groups,
		Tablet_Pad_Group_Track{
			group = group,
			rings = make([dynamic]^Zwp_Tablet_Pad_Ring_V2),
			strips = make([dynamic]^Zwp_Tablet_Pad_Strip_V2),
			dials = make([dynamic]^Zwp_Tablet_Pad_Dial_V2),
		},
	)
	wl_proxy_add_listener(as_proxy(group), rawptr(&g_tablet_pad_group_listener), rawptr(pad))
}

@(private = "file")
tablet_pad_path :: proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2, path: cstring) {}

@(private = "file")
tablet_pad_buttons :: proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2, buttons: u32) {}

@(private = "file")
tablet_pad_done :: proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2) {}

@(private = "file")
tablet_pad_button :: proc "c" (
	data: rawptr,
	pad: ^Zwp_Tablet_Pad_V2,
	time: u32,
	button: u32,
	state: u32,
) {}

@(private = "file")
tablet_pad_enter :: proc "c" (
	data: rawptr,
	pad: ^Zwp_Tablet_Pad_V2,
	serial: u32,
	tablet: ^Zwp_Tablet_V2,
	surface: ^Wl_Surface,
) {}

@(private = "file")
tablet_pad_leave :: proc "c" (
	data: rawptr,
	pad: ^Zwp_Tablet_Pad_V2,
	serial: u32,
	surface: ^Wl_Surface,
) {}

@(private = "file")
tablet_pad_removed :: proc "c" (data: rawptr, pad: ^Zwp_Tablet_Pad_V2) {
	context = info.platform.wl_saved_context
	if pad == nil {return}
	idx := wl_tablet_pad_find(pad)
	if idx >= 0 {wl_tablet_pad_destroy_at(idx)} else {zwp_tablet_pad_destroy(pad)}
}

@(private = "file")
tablet_pad_group_buttons :: proc "c" (
	data: rawptr,
	group: ^Zwp_Tablet_Pad_Group_V2,
	buttons: ^Wl_Array,
) {}

@(private = "file")
tablet_pad_group_ring :: proc "c" (
	data: rawptr,
	group: ^Zwp_Tablet_Pad_Group_V2,
	ring: ^Zwp_Tablet_Pad_Ring_V2,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	pad := (^Zwp_Tablet_Pad_V2)(data)
	if pad == nil || group == nil || ring == nil {return}
	pidx := wl_tablet_pad_find(pad)
	if pidx < 0 {return}
	gidx := wl_tablet_pad_group_find(pidx, group)
	if gidx < 0 {return}
	for r in p.wl_pads[pidx].groups[gidx].rings {
		if r == ring {return}
	}
	append(&p.wl_pads[pidx].groups[gidx].rings, ring)
	wl_proxy_add_listener(as_proxy(ring), rawptr(&g_tablet_pad_ring_listener), rawptr(group))
}

@(private = "file")
tablet_pad_group_strip :: proc "c" (
	data: rawptr,
	group: ^Zwp_Tablet_Pad_Group_V2,
	strip: ^Zwp_Tablet_Pad_Strip_V2,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	pad := (^Zwp_Tablet_Pad_V2)(data)
	if pad == nil || group == nil || strip == nil {return}
	pidx := wl_tablet_pad_find(pad)
	if pidx < 0 {return}
	gidx := wl_tablet_pad_group_find(pidx, group)
	if gidx < 0 {return}
	for s in p.wl_pads[pidx].groups[gidx].strips {
		if s == strip {return}
	}
	append(&p.wl_pads[pidx].groups[gidx].strips, strip)
	wl_proxy_add_listener(as_proxy(strip), rawptr(&g_tablet_pad_strip_listener), rawptr(group))
}

@(private = "file")
tablet_pad_group_modes :: proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2, modes: u32) {}

@(private = "file")
tablet_pad_group_done :: proc "c" (data: rawptr, group: ^Zwp_Tablet_Pad_Group_V2) {}

@(private = "file")
tablet_pad_group_mode_switch :: proc "c" (
	data: rawptr,
	group: ^Zwp_Tablet_Pad_Group_V2,
	time: u32,
	serial: u32,
	mode: u32,
) {}

@(private = "file")
tablet_pad_group_dial :: proc "c" (
	data: rawptr,
	group: ^Zwp_Tablet_Pad_Group_V2,
	dial: ^Zwp_Tablet_Pad_Dial_V2,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	pad := (^Zwp_Tablet_Pad_V2)(data)
	if pad == nil || group == nil || dial == nil {return}
	pidx := wl_tablet_pad_find(pad)
	if pidx < 0 {return}
	gidx := wl_tablet_pad_group_find(pidx, group)
	if gidx < 0 {return}
	for d in p.wl_pads[pidx].groups[gidx].dials {
		if d == dial {return}
	}
	append(&p.wl_pads[pidx].groups[gidx].dials, dial)
	wl_proxy_add_listener(as_proxy(dial), rawptr(&g_tablet_pad_dial_listener), rawptr(group))
}

@(private = "file")
tablet_pad_ring_source :: proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2, source: u32) {}

@(private = "file")
tablet_pad_ring_angle :: proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2, degrees: i32) {}

@(private = "file")
tablet_pad_ring_stop :: proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2) {}

@(private = "file")
tablet_pad_ring_frame :: proc "c" (data: rawptr, ring: ^Zwp_Tablet_Pad_Ring_V2, time: u32) {}

@(private = "file")
tablet_pad_strip_source :: proc "c" (data: rawptr, strip: ^Zwp_Tablet_Pad_Strip_V2, source: u32) {}

@(private = "file")
tablet_pad_strip_position :: proc "c" (
	data: rawptr,
	strip: ^Zwp_Tablet_Pad_Strip_V2,
	position: u32,
) {}

@(private = "file")
tablet_pad_strip_stop :: proc "c" (data: rawptr, strip: ^Zwp_Tablet_Pad_Strip_V2) {}

@(private = "file")
tablet_pad_strip_frame :: proc "c" (data: rawptr, strip: ^Zwp_Tablet_Pad_Strip_V2, time: u32) {}

@(private = "file")
tablet_pad_dial_delta :: proc "c" (data: rawptr, dial: ^Zwp_Tablet_Pad_Dial_V2, value120: i32) {}

@(private = "file")
tablet_pad_dial_frame :: proc "c" (data: rawptr, dial: ^Zwp_Tablet_Pad_Dial_V2, time: u32) {}

@(private = "file")
keyboard_keymap :: proc "c" (
	data: rawptr,
	keyboard: ^Wl_Keyboard,
	format: u32,
	fd: i32,
	size: u32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if format != WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1 || size == 0 {
		posix.close(posix.FD(fd))
		return
	}
	mapping := posix.mmap(nil, c.size_t(size), {.READ}, {.PRIVATE}, posix.FD(fd), 0)
	posix.close(posix.FD(fd))
	if mapping == nil || mapping == posix.MAP_FAILED {return}

	if p.wl_xkb_state != nil {xkb_state_unref(p.wl_xkb_state); p.wl_xkb_state = nil}
	if p.wl_xkb_keymap != nil {xkb_keymap_unref(p.wl_xkb_keymap); p.wl_xkb_keymap = nil}
	if p.wl_keymap_data != nil {posix.munmap(p.wl_keymap_data, c.size_t(p.wl_keymap_size))}

	p.wl_keymap_data, p.wl_keymap_size = mapping, uint(size)
	if p.wl_xkb_context == nil && xkb_context_new != nil {
		p.wl_xkb_context = xkb_context_new(XKB_CONTEXT_NO_FLAGS)
	}
	if p.wl_xkb_context == nil {return}
	p.wl_xkb_keymap = xkb_keymap_new_from_string(
		p.wl_xkb_context,
		cstring(mapping),
		XKB_KEYMAP_FORMAT_TEXT_V1,
		XKB_KEYMAP_COMPILE_NO_FLAGS,
	)
	if p.wl_xkb_keymap != nil {p.wl_xkb_state = xkb_state_new(p.wl_xkb_keymap)}
}

@(private = "file")
keyboard_enter :: proc "c" (
	data: rawptr,
	keyboard: ^Wl_Keyboard,
	serial: u32,
	surface: ^Wl_Surface,
	keys: ^Wl_Array,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_last_serial = serial
	win := wl_window_by_surface(surface)
	if win != nil {
		if keys != nil && keys.data != nil {
			count := int(keys.size / 4)
			vals := ([^]u32)(keys.data)
			for i in 0 ..< count {
				k := key_from_api(vals[i] + 8)
				info.keyboard[u16(k) % KEY_FINAL].current = true
			}
		}
		wl_apply_activated(win, true)
	}
}

@(private = "file")
keyboard_leave :: proc "c" (
	data: rawptr,
	keyboard: ^Wl_Keyboard,
	serial: u32,
	surface: ^Wl_Surface,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_last_serial = serial
	win := wl_window_by_surface(surface)
	if win != nil {wl_apply_activated(win, false)}
	reset_key()
}

@(private = "file")
keyboard_key :: proc "c" (
	data: rawptr,
	keyboard: ^Wl_Keyboard,
	serial: u32,
	time: u32,
	key: u32,
	state: u32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_last_serial = serial
	win := p.wl_focus_window
	if win == nil {return}
	pressed := state == WL_KEYBOARD_KEY_STATE_PRESSED

	k := key_from_api(key + 8)
	repeat := p.wl_xkb_state != nil && info.keyboard[u16(k) % KEY_FINAL].current && pressed

	if pressed && p.wl_xkb_state != nil {
		buf: [128]u8
		n := xkb_state_key_get_utf8(p.wl_xkb_state, key + 8, cstring(&buf[0]), uint(len(buf)))
		if n > 0 {
			bytes := buf[:int(n)]
			for len(bytes) > 0 {
				r, sz := utf8.decode_rune(bytes)
				key_char_callback(win, u32(r))
				bytes = bytes[sz:]
			}
		}
	}

	wl_update_mods(win)
	key_callback(win, k, win.internal.mod, repeat, pressed)
}

@(private = "file")
keyboard_modifiers :: proc "c" (
	data: rawptr,
	keyboard: ^Wl_Keyboard,
	serial: u32,
	depressed: u32,
	latched: u32,
	locked: u32,
	group: u32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_last_serial = serial
	if p.wl_xkb_state != nil {
		xkb_state_update_mask(p.wl_xkb_state, depressed, latched, locked, 0, 0, group)
	}
}

@(private = "file")
keyboard_repeat_info :: proc "c" (
	data: rawptr,
	keyboard: ^Wl_Keyboard,
	rate: i32,
	delay: i32,
) {}

// ---------------------------------------------------------------------------
// Output listeners
// ---------------------------------------------------------------------------

@(private = "file")
output_geometry :: proc "c" (
	data: rawptr,
	output: ^Wl_Output,
	x, y: i32,
	phys_w, phys_h: i32,
	subpixel: i32,
	make: cstring,
	model: cstring,
	transform: i32,
) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o == nil {return}
	o.x, o.y = x, y
	o.phys_w, o.phys_h = phys_w, phys_h
	name := string(model)
	if len(name) == 0 {name = string(make)}
	n := min(len(name), len(o.name) - 1)
	for i in 0 ..< n {o.name[i] = u8(name[i])}
	o.name[n] = 0
	o.name_len = n
}

@(private = "file")
output_mode :: proc "c" (
	data: rawptr,
	output: ^Wl_Output,
	flags: u32,
	width, height: i32,
	refresh: i32,
) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o == nil {return}
	if (flags & 1) != 0 { 	// WL_OUTPUT_MODE_CURRENT
		o.w, o.h = width, height
		o.refresh = f32(refresh) / 1000.0
	}
}

@(private = "file")
output_done :: proc "c" (data: rawptr, output: ^Wl_Output) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o != nil {o.done = true}
}

@(private = "file")
output_scale :: proc "c" (data: rawptr, output: ^Wl_Output, factor: i32) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o != nil {o.scale = factor}
}

@(private = "file")
output_name :: proc "c" (data: rawptr, output: ^Wl_Output, name: cstring) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o == nil || name == nil {return}
	str := string(name)
	n := min(len(str), len(o.name) - 1)
	for i in 0 ..< n {o.name[i] = u8(str[i])}
	o.name[n] = 0
	o.name_len = n
}

@(private = "file")
output_description :: proc "c" (data: rawptr, output: ^Wl_Output, description: cstring) {}

@(private = "file")
wl_setup_xdg_output :: proc(o: ^Wayland_Output) {
	p := &info.platform
	if p.wl_xdg_output_manager == nil || o == nil || o.xdg_output != nil {return}
	o.xdg_output = zxdg_output_manager_get(p.wl_xdg_output_manager, o.proxy)
	if o.xdg_output != nil {
		wl_proxy_add_listener(
			as_proxy(o.xdg_output),
			rawptr(&g_xdg_output_listener),
			rawptr(o),
		)
	}
}

@(private = "file")
xdg_output_logical_position :: proc "c" (
	data: rawptr,
	output: ^Zxdg_Output_V1,
	x: i32,
	y: i32,
) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o == nil {return}
	o.logical_x, o.logical_y = x, y
	o.has_logical = true
}

@(private = "file")
xdg_output_logical_size :: proc "c" (
	data: rawptr,
	output: ^Zxdg_Output_V1,
	width: i32,
	height: i32,
) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o == nil {return}
	o.logical_w, o.logical_h = width, height
	o.has_logical = true
}

@(private = "file")
xdg_output_done :: proc "c" (data: rawptr, output: ^Zxdg_Output_V1) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o != nil {o.xdg_done = true}
}

@(private = "file")
xdg_output_name :: proc "c" (data: rawptr, output: ^Zxdg_Output_V1, name: cstring) {
	context = info.platform.wl_saved_context
	o := (^Wayland_Output)(data)
	if o == nil || name == nil {return}
	str := string(name)
	n := min(len(str), len(o.xdg_name) - 1)
	for i in 0 ..< n {o.xdg_name[i] = u8(str[i])}
	o.xdg_name[n] = 0
	o.xdg_name_len = n
}

@(private = "file")
xdg_output_description :: proc "c" (
	data: rawptr,
	output: ^Zxdg_Output_V1,
	description: cstring,
) {}

@(private = "file")
locked_pointer_locked :: proc "c" (data: rawptr, locked: ^Zwp_Locked_Pointer_V1) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win != nil {win.internal.capture_mouse = true}
}

@(private = "file")
locked_pointer_unlocked :: proc "c" (data: rawptr, locked: ^Zwp_Locked_Pointer_V1) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win != nil {win.internal.capture_mouse = false}
}

@(private = "file")
relative_pointer_motion :: proc "c" (
	data: rawptr,
	relative: ^Zwp_Relative_Pointer_V1,
	time_hi: u32,
	time_lo: u32,
	dx: i32,
	dy: i32,
	dx_unaccel: i32,
	dy_unaccel: i32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	win := (^Window)(data)
	if win == nil {win = p.wl_pointer_inside}
	if win == nil {win = p.wl_relative_win}
	if win == nil {return}
	vx, vy := wl_fixed_to_f32(dx), wl_fixed_to_f32(dy)
	info.vector_x, info.vector_y = vx, vy
	raw_motion_callback(win, vx, vy)
}

@(private = "file")
activation_token_done :: proc "c" (
	data: rawptr,
	token_proxy: ^Xdg_Activation_Token_V1,
	token_str: cstring,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	req := (^Activation_Request)(data)
	if req == nil {return}
	if token_str != nil && p.wl_activation != nil && req.surface != nil {
		xdg_activation_activate(p.wl_activation, token_str, req.surface)
	}
	if req.token != nil {xdg_activation_token_destroy(req.token); req.token = nil}
	req.done = true
	for i in 0 ..< len(p.wl_activation_requests) {
		if p.wl_activation_requests[i] == req {
			ordered_remove(&p.wl_activation_requests, i)
			break
		}
	}
	free(req)
}

@(private = "file")
wl_request_activation :: proc(win: ^Window) {
	p := &info.platform
	if p.wl_activation == nil || win == nil || win.src.wl_surface == nil {return}
	req := new(Activation_Request)
	req.surface = win.src.wl_surface
	req.token = xdg_activation_get_token(p.wl_activation)
	if req.token == nil {free(req); return}
	wl_proxy_add_listener(
		as_proxy(req.token),
		rawptr(&g_activation_token_listener),
		rawptr(req),
	)
	if p.wl_seat != nil {
		xdg_activation_token_set_serial(req.token, p.wl_last_serial, p.wl_seat)
	}
	app_id := strings.clone_to_cstring(p.class_name, context.temp_allocator)
	xdg_activation_token_set_app_id(req.token, app_id)
	xdg_activation_token_set_surface(req.token, req.surface)
	xdg_activation_token_commit(req.token)
	append(&p.wl_activation_requests, req)
}

// ---------------------------------------------------------------------------
// libdecor integration
// ---------------------------------------------------------------------------

@(private = "file")
wl_libdecor_init :: proc() -> bool {
	p := &info.platform
	if p.wl_libdecor != nil {return true}
	if p.wl_libdecor_failed {return false}
	if !libdecor_load() {
		p.wl_libdecor_failed = true
		debug_report(.Warning, .Platform, "libdecor not available; falling back to server decorations")
		return false
	}
	p.wl_libdecor = libdecor_new(p.wl_display, &g_libdecor_interface)
	if p.wl_libdecor == nil {
		p.wl_libdecor_failed = true
		debug_report(.Warning, .Platform, "libdecor rejected this compositor; falling back")
		libdecor_unload()
		return false
	}
	p.wl_libdecor_active = true
	debug_report(.Info, .Platform, "using libdecor for client-side decorations")
	return true
}

@(private = "file")
wl_libdecor_dispatch :: proc(timeout: i32) {
	p := &info.platform
	if p.wl_libdecor == nil || libdecor_dispatch == nil {return}
	p.wl_saved_context = context
	// Callbacks fired from here may call back into window code that would
	// otherwise dispatch again on the same display (re-entrant reads).
	was := p.wl_dispatching
	p.wl_dispatching = true
	libdecor_dispatch(p.wl_libdecor, timeout)
	p.wl_dispatching = was
}

@(private = "file")
libdecor_error :: proc "c" (context_ptr: ^Libdecor, error: i32, message: cstring) {
	context = info.platform.wl_saved_context
	debug_report(.Error, .Platform, string(message))
}

@(private = "file")
libdecor_frame_configure :: proc "c" (
	frame: ^Libdecor_Frame,
	configuration: ^Libdecor_Configuration,
	user_data: rawptr,
) {
	context = info.platform.wl_saved_context
	win := (^Window)(user_data)
	if win == nil || frame == nil {return}
	ws := &win.src

	width, height := win.w, win.h
	if libdecor_configuration_get_content_size != nil &&
	   libdecor_configuration_get_content_size(configuration, frame, &width, &height) {
		if width <= 0 || height <= 0 {width, height = win.w, win.h}
	}

	maximized, fullscreen, activated := ws.wl_maximized, ws.wl_fullscreen, ws.wl_activated
	suspended := ws.wl_minimized
	if libdecor_configuration_get_window_state != nil {
		state: i32
		if libdecor_configuration_get_window_state(configuration, &state) {
			maximized = (state & LIBDECOR_WINDOW_STATE_MAXIMIZED) != 0
			fullscreen = (state & LIBDECOR_WINDOW_STATE_FULLSCREEN) != 0
			activated = (state & LIBDECOR_WINDOW_STATE_ACTIVE) != 0
			suspended = (state & LIBDECOR_WINDOW_STATE_SUSPENDED) != 0
		}
	}

	scale := wl_scale_int(win)
	if ew := wl_win_egl_window(win); ew != nil {
		wl_egl_window_resize(ew, width * scale, height * scale, 0, 0)
	}
	if ws.gl_context != nil {ws.wl_mapped = true}

	if libdecor_state_new != nil && libdecor_frame_commit != nil {
		state := libdecor_state_new(width, height)
		if state != nil {
			libdecor_frame_commit(frame, state, configuration)
			if libdecor_state_free != nil {libdecor_state_free(state)}
		}
	}

	old_maximized, old_minimized := ws.wl_maximized, ws.wl_minimized
	ws.wl_maximized, ws.wl_fullscreen = maximized, fullscreen
	if suspended {
		ws.wl_suspended = true
		ws.wl_minimized = true
	} else if ws.wl_suspended {
		ws.wl_suspended = false
		ws.wl_minimized = false
	}
	ws.wl_configured = true

	size_changed := win.w != width || win.h != height
	if size_changed {
		win.w, win.h = width, height
		ws.wl_pending_w, ws.wl_pending_h = width, height
		window_resized_callback(win, width, height)
		if WL_ADVANCED_SMOOTH_RESIZE {
			window_refresh_callback(win, 0, 0, width, height)
		}
	}

	if maximized && !old_maximized {
		window_maximized_callback(win, win.x, win.y, win.w, win.h)
	} else if !maximized && old_maximized {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
	if ws.wl_minimized && !old_minimized {
		window_minimized_callback(win)
	} else if !ws.wl_minimized && old_minimized && maximized == old_maximized {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
	wl_apply_activated(win, activated)
}

@(private = "file")
libdecor_frame_close :: proc "c" (frame: ^Libdecor_Frame, user_data: rawptr) {
	context = info.platform.wl_saved_context
	win := (^Window)(user_data)
	if win != nil && !win.internal.should_close {window_close_callback(win)}
}

@(private = "file")
libdecor_frame_commit_cb :: proc "c" (frame: ^Libdecor_Frame, user_data: rawptr) {
	context = info.platform.wl_saved_context
	win := (^Window)(user_data)
	if win == nil || win.src.wl_surface == nil {return}
	wl_surface_commit(win.src.wl_surface)
}

@(private = "file")
libdecor_frame_dismiss_popup :: proc "c" (
	frame: ^Libdecor_Frame,
	seat_name: cstring,
	user_data: rawptr,
) {}

@(private = "file")
icon_manager_size :: proc "c" (
	data: rawptr,
	manager: ^Xdg_Toplevel_Icon_Manager_V1,
	size: i32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	for s in p.wl_icon_sizes {
		if s == size {return}
	}
	append(&p.wl_icon_sizes, size)
}
@(private = "file")
icon_manager_done :: proc "c" (data: rawptr, manager: ^Xdg_Toplevel_Icon_Manager_V1) {}

// ---------------------------------------------------------------------------
// xdg listeners
// ---------------------------------------------------------------------------

@(private = "file")
xdg_wm_base_ping :: proc "c" (data: rawptr, wm: ^Xdg_Wm_Base, serial: u32) {
	context = info.platform.wl_saved_context
	xdg_wm_base_pong(wm, serial)
}

@(private = "file")
xdg_surface_configure :: proc "c" (data: rawptr, surface: ^Xdg_Surface, serial: u32) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil {return}
	ws := &win.src
	ws.wl_configured = true
	if WL_ADVANCED_SMOOTH_RESIZE {
		ws.wl_ack_serial = serial
		ws.wl_ack_pending = true
	} else {
		xdg_surface_ack_configure(surface, serial)
	}
	size_changed := false
	if ws.wl_pending_w > 0 && ws.wl_pending_h > 0 {
		if ws.wl_pending_w != win.w || ws.wl_pending_h != win.h {
			win.w, win.h = ws.wl_pending_w, ws.wl_pending_h
			size_changed = true
			scale := wl_scale_int(win)
			if ew := wl_win_egl_window(win); ew != nil {
				wl_egl_window_resize(ew, win.w * scale, win.h * scale, 0, 0)
			}
		}
	}
	if ws.gl_context == nil && !ws.wl_expect_gl {
		wl_ensure_window_buffer(win, win.w, win.h)
	}
	if ws.gl_context != nil {ws.wl_mapped = true}
	xdg_surface_set_window_geometry(surface, 0, 0, win.w, win.h)
	if size_changed {window_resized_callback(win, win.w, win.h)}
	if WL_ADVANCED_SMOOTH_RESIZE && (ws.wl_resizing || size_changed) {
		window_refresh_callback(win, 0, 0, win.w, win.h)
	}
	if ws.gl_context == nil && !ws.wl_expect_gl && !ws.wl_hidden {
		if !ws.wl_mapped || size_changed {wl_window_commit_buffer(win)}
	}
}

@(private = "file")
xdg_toplevel_configure :: proc "c" (
	data: rawptr,
	toplevel: ^Xdg_Toplevel,
	width, height: i32,
	states: ^Wl_Array,
) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil {return}
	ws := &win.src
	ws.wl_pending_w, ws.wl_pending_h = width, height
	maximized, fullscreen, activated, suspended, resizing :=
		false, false, false, false, false
	if states != nil && states.data != nil {
		count := int(states.size / 4)
		vals := ([^]u32)(states.data)
		for i in 0 ..< count {
			switch vals[i] {
			case XDG_TOPLEVEL_STATE_MAXIMIZED:
				maximized = true
			case XDG_TOPLEVEL_STATE_FULLSCREEN:
				fullscreen = true
			case XDG_TOPLEVEL_STATE_ACTIVATED:
				activated = true
			case XDG_TOPLEVEL_STATE_SUSPENDED:
				suspended = true
			case XDG_TOPLEVEL_STATE_RESIZING:
				resizing = true
			}
		}
	}
	old_maximized, old_minimized := ws.wl_maximized, ws.wl_minimized
	ws.wl_maximized, ws.wl_fullscreen = maximized, fullscreen
	ws.wl_resizing = resizing
	if suspended {
		ws.wl_suspended = true
		ws.wl_minimized = true
	} else if ws.wl_suspended {
		ws.wl_suspended = false
		ws.wl_minimized = false
	}
	if maximized && !old_maximized {
		window_maximized_callback(win, win.x, win.y, win.w, win.h)
	} else if !maximized && old_maximized {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
	if ws.wl_minimized && !old_minimized {
		window_minimized_callback(win)
	} else if !ws.wl_minimized && old_minimized && maximized == old_maximized {
		window_restored_callback(win, win.x, win.y, win.w, win.h)
	}
	wl_apply_activated(win, activated)
}

@(private = "file")
xdg_toplevel_configure_bounds :: proc "c" (
	data: rawptr,
	toplevel: ^Xdg_Toplevel,
	width, height: i32,
) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil {return}
	win.src.wl_bounds_w, win.src.wl_bounds_h = width, height
}

@(private = "file")
xdg_toplevel_wm_capabilities :: proc "c" (
	data: rawptr,
	toplevel: ^Xdg_Toplevel,
	capabilities: ^Wl_Array,
) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win == nil {return}
	caps: u32 = 0
	if capabilities != nil && capabilities.data != nil {
		count := int(capabilities.size / 4)
		vals := ([^]u32)(capabilities.data)
		for i in 0 ..< count {
			switch vals[i] {
			case XDG_WM_CAPABILITY_WINDOW_MENU:
				caps |= 1 << 0
			case XDG_WM_CAPABILITY_MAXIMIZE:
				caps |= 1 << 1
			case XDG_WM_CAPABILITY_FULLSCREEN:
				caps |= 1 << 2
			case XDG_WM_CAPABILITY_MINIMIZE:
				caps |= 1 << 3
			}
		}
	}
	win.src.wl_wm_caps = caps
	win.src.wl_wm_caps_set = true
}

@(private = "file")
xdg_toplevel_close :: proc "c" (data: rawptr, toplevel: ^Xdg_Toplevel) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win != nil {window_close_callback(win)}
}

@(private = "file")
zxdg_toplevel_decoration_configure :: proc "c" (
	data: rawptr,
	dec: ^Zxdg_Toplevel_Decoration,
	mode: u32,
) {
	context = info.platform.wl_saved_context
	win := (^Window)(data)
	if win != nil {win.src.wl_decoration_mode = mode}
}

// ---------------------------------------------------------------------------
// Clipboard listeners
// ---------------------------------------------------------------------------

@(private = "file")
wl_clear_mimes :: proc(mimes: []string, count: ^int) {
	for i in 0 ..< count^ {delete(mimes[i])}
	count^ = 0
}

@(private = "file")
wl_take_pending_mimes :: proc(dst: []string, dst_count: ^int) -> int {
	p := &info.platform
	wl_clear_mimes(dst, dst_count)
	n := min(p.wl_pending_mime_count, len(dst))
	for i in 0 ..< n {dst[i] = p.wl_pending_mimes[i]}
	dst_count^ = n
	for i := n; i < p.wl_pending_mime_count; i += 1 {delete(p.wl_pending_mimes[i])}
	p.wl_pending_mime_count = 0
	return n
}

@(private = "file")
wl_window_alive :: proc(win: ^Window) -> bool {
	if win == nil {return false}
	for _, w in info.platform.wl_windows {
		if w == win {return true}
	}
	return false
}

@(private = "file")
wl_mime_index :: proc(mimes: []string, count: int, mime: string) -> int {
	for i in 0 ..< count {
		if mimes[i] == mime {return i}
	}
	return -1
}

@(private = "file")
wl_mime_to_type :: proc(mimes: []string, count: int) -> (Transfer_Type, int) {
	for i in 0 ..< count {
		m := mimes[i]
		if m == "text/uri-list" {return .File, i}
		if m == "text/plain;charset=utf-8" || m == "text/plain" || m == "UTF8_STRING" {
			return .Text, i
		}
		if m == "image/png" || m == "image/x-icon" {return .Image, i}
	}
	return .None, -1
}

@(private = "file")
wl_receive_offer :: proc(offer: ^Wl_Data_Offer, mime: cstring, serial: u32) -> []u8 {
	p := &info.platform
	fds: [2]posix.FD
	if !wl_pipe_cloexec(&fds) {return nil}
	wl_data_offer_accept(offer, serial, mime)
	wl_data_offer_receive(offer, mime, i32(fds[1]))
	wl_flush(p.wl_display)
	posix.close(fds[1])

	out := make([dynamic]u8, context.temp_allocator)
	buf: [4096]u8
	deadline := wl_time_ns() + 5_000_000_000
	for wl_time_ns() < deadline {
		pfd := posix.pollfd {
			fd     = fds[0],
			events = {.IN},
		}
		r := posix.poll(&pfd, 1, 100)
		if r < 0 {
			if posix.errno() == .EINTR {continue}
			break
		}
		if r == 0 {
			wl_dispatch_pending(p.wl_display)
			continue
		}
		n := posix.read(fds[0], &buf[0], len(buf))
		if n < 0 {
			if posix.errno() == .EINTR || posix.errno() == .EAGAIN {continue}
			break
		}
		if n == 0 {break}
		append(&out, ..buf[:int(n)])
	}
	posix.close(fds[0])
	return out[:]
}

@(private = "file")
data_offer_offer :: proc "c" (data: rawptr, offer: ^Wl_Data_Offer, mime: cstring) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if mime == nil {return}
	if p.wl_pending_mime_count < len(p.wl_pending_mimes) {
		p.wl_pending_mimes[p.wl_pending_mime_count] = strings.clone(string(mime))
		p.wl_pending_mime_count += 1
	}
}

@(private = "file")
data_source_target :: proc "c" (data: rawptr, source: ^Wl_Data_Source, mime: cstring) {}
@(private = "file")
data_source_send :: proc "c" (data: rawptr, source: ^Wl_Data_Source, mime: cstring, fd: i32) {
	context = info.platform.wl_saved_context
	p := &info.platform
	data := p.wl_selection.data
	for len(data) > 0 {
		n := posix.write(posix.FD(fd), raw_data(data), uint(len(data)))
		if n < 0 {
			if posix.errno() == .EINTR {continue}
			break
		}
		if n == 0 {break}
		data = data[int(n):]
	}
	posix.close(posix.FD(fd))
}
@(private = "file")
data_source_cancelled :: proc "c" (data: rawptr, source: ^Wl_Data_Source) {
	context = info.platform.wl_saved_context
	p := &info.platform
	destroy_transfer_data(p.wl_selection)
	p.wl_selection = {}
}

@(private = "file")
data_device_data_offer :: proc "c" (
	data: rawptr,
	device: ^Wl_Data_Device,
	offer: ^Wl_Data_Offer,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if offer == nil {return}
	if p.wl_pending_offer != nil &&
	   p.wl_pending_offer != offer &&
	   p.wl_pending_offer != p.wl_data_offer &&
	   p.wl_pending_offer != p.wl_dnd_offer {
		wl_data_offer_destroy(p.wl_pending_offer)
	}
	wl_clear_mimes(p.wl_pending_mimes[:], &p.wl_pending_mime_count)
	p.wl_pending_offer = offer
	wl_proxy_add_listener(as_proxy(offer), rawptr(&g_data_offer_listener), nil)
}

@(private = "file")
data_device_enter :: proc "c" (
	data: rawptr,
	device: ^Wl_Data_Device,
	serial: u32,
	surface: ^Wl_Surface,
	x: i32,
	y: i32,
	offer: ^Wl_Data_Offer,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if p.wl_dnd_offer != nil && p.wl_dnd_offer != offer {
		if p.wl_data_offer == p.wl_dnd_offer {p.wl_data_offer = nil}
		wl_data_offer_destroy(p.wl_dnd_offer)
	}
	wl_clear_mimes(p.wl_dnd_mimes[:], &p.wl_dnd_mime_count)
	p.wl_dnd_offer = offer
	p.wl_dnd_win = wl_window_by_surface(surface)
	p.wl_dnd_serial = serial
	p.wl_dnd_x, p.wl_dnd_y = x, y
	p.wl_dnd_type = .None
	p.wl_dnd_mime = ""
	if offer != nil && offer == p.wl_pending_offer {
		p.wl_pending_offer = nil
		p.wl_dnd_mime_count = wl_take_pending_mimes(p.wl_dnd_mimes[:], &p.wl_dnd_mime_count)
		type, index := wl_mime_to_type(p.wl_dnd_mimes[:], p.wl_dnd_mime_count)
		p.wl_dnd_type = type
		if index >= 0 {
			p.wl_dnd_mime = p.wl_dnd_mimes[index]
			mime := strings.clone_to_cstring(p.wl_dnd_mime, context.temp_allocator)
			wl_data_offer_accept(offer, serial, mime)
		}
	}
	if p.wl_dnd_win != nil {
		data_drag_callback(p.wl_dnd_win, p.wl_dnd_type, .Enter, x, y)
	}
}

@(private = "file")
data_device_leave :: proc "c" (data: rawptr, device: ^Wl_Data_Device) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if p.wl_dnd_win != nil {
		data_drag_callback(p.wl_dnd_win, p.wl_dnd_type, .Exit, p.wl_dnd_x, p.wl_dnd_y)
	}
	if p.wl_dnd_offer != nil {
		if p.wl_data_offer == p.wl_dnd_offer {p.wl_data_offer = nil}
		if p.wl_pending_offer == p.wl_dnd_offer {p.wl_pending_offer = nil}
		wl_data_offer_destroy(p.wl_dnd_offer)
		p.wl_dnd_offer = nil
	}
	p.wl_dnd_win = nil
	p.wl_dnd_mime = ""
	wl_clear_mimes(p.wl_dnd_mimes[:], &p.wl_dnd_mime_count)
}

@(private = "file")
data_device_motion :: proc "c" (
	data: rawptr,
	device: ^Wl_Data_Device,
	time: u32,
	x: i32,
	y: i32,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	p.wl_dnd_x, p.wl_dnd_y = x, y
	if p.wl_dnd_win != nil {
		mouse_motion_callback(p.wl_dnd_win, x, y)
		data_drag_callback(p.wl_dnd_win, p.wl_dnd_type, .Move, x, y)
	}
}

@(private = "file")
wl_hex_digit :: proc(ch: u8) -> u8 {
	switch {
	case ch >= '0' && ch <= '9':
		return ch - '0'
	case ch >= 'a' && ch <= 'f':
		return ch - 'a' + 10
	case ch >= 'A' && ch <= 'F':
		return ch - 'A' + 10
	}
	return 0
}

@(private = "file")
wl_emit_uri_drops :: proc(win: ^Window, list: string) {
	for line in strings.split_lines(list, context.temp_allocator) {
		if len(line) == 0 || line[0] == '#' {continue}
		path := line
		if strings.has_prefix(path, "file://") {
			path = path[7:]
			for len(path) > 0 && path[0] != '/' {path = path[1:]}
		}
		out := make([dynamic]u8, context.temp_allocator)
		i := 0
		for i < len(path) {
			if path[i] == '%' && i + 2 < len(path) {
				append(&out, wl_hex_digit(path[i + 1]) * 16 + wl_hex_digit(path[i + 2]))
				i += 3
			} else {
				append(&out, path[i])
				i += 1
			}
		}
		append(&out, 0)
		data_drop_callback(win, cstring(raw_data(out)), uint(len(out)), .File)
	}
}

@(private = "file")
data_device_drop :: proc "c" (data: rawptr, device: ^Wl_Data_Device) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if p.wl_dnd_offer == nil || p.wl_dnd_win == nil || p.wl_dnd_mime == "" {return}
	win, offer, dtype := p.wl_dnd_win, p.wl_dnd_offer, p.wl_dnd_type
	mime := strings.clone_to_cstring(p.wl_dnd_mime, context.temp_allocator)
	bytes := wl_receive_offer(offer, mime, p.wl_dnd_serial)
	if len(bytes) == 0 || !wl_window_alive(win) {return}
	if dtype == .File {
		wl_emit_uri_drops(win, string(bytes))
		return
	}
	out := make([]u8, len(bytes) + 1, context.temp_allocator)
	copy(out, bytes)
	out[len(bytes)] = 0
	data_drop_callback(win, cstring(raw_data(out)), uint(len(out)), dtype)
}

@(private = "file")
data_device_selection :: proc "c" (
	data: rawptr,
	device: ^Wl_Data_Device,
	offer: ^Wl_Data_Offer,
) {
	context = info.platform.wl_saved_context
	p := &info.platform
	if offer == nil {
		if p.wl_data_offer != nil {
			if p.wl_dnd_offer == p.wl_data_offer {p.wl_dnd_offer = nil}
			if p.wl_pending_offer == p.wl_data_offer {p.wl_pending_offer = nil}
			wl_data_offer_destroy(p.wl_data_offer)
			p.wl_data_offer = nil
		}
		wl_clear_mimes(p.wl_clip_mimes[:], &p.wl_clip_mime_count)
		return
	}
	if p.wl_data_offer == offer {return}
	if p.wl_data_offer != nil {
		if p.wl_dnd_offer == p.wl_data_offer {p.wl_dnd_offer = nil}
		wl_data_offer_destroy(p.wl_data_offer)
	}
	if p.wl_pending_offer == offer {p.wl_pending_offer = nil}
	p.wl_data_offer = offer
	p.wl_clip_mime_count = wl_take_pending_mimes(p.wl_clip_mimes[:], &p.wl_clip_mime_count)
}

// ---------------------------------------------------------------------------
// Init / deinit
// ---------------------------------------------------------------------------

wayland_init :: proc(class_name: string, flags: Init_Flags) -> i32 {
	init_xdg_interfaces()
	init_tablet_interfaces()
	wl_load_optional_libs()
	p := &info.platform
	p.class_name = class_name
	p.wl_libdecor_requested = .LibDecor in flags

	p.wl_display = wl_display_connect(nil)
	if p.wl_display == nil {
		debug_report(.Error, .Wayland, "wl_display_connect failed (no Wayland compositor?)")
		return -1
	}

	p.wl_windows = make(map[^Wl_Surface]^Window)
	p.wl_outputs = make([dynamic]^Wayland_Output)
	p.wl_activation_requests = make([dynamic]^Activation_Request)
	p.wl_touches = make([dynamic]Touch_Track)
	p.wl_tablets = make([dynamic]^Zwp_Tablet_V2)
	p.wl_pens = make([dynamic]Pen_Track)
	p.wl_pads = make([dynamic]Tablet_Pad_Track)
	p.wl_globals = make([dynamic]Wl_Global_Entry)
	p.wl_icon_sizes = make([dynamic]i32)

	p.wl_registry = (^Wl_Registry)(
		wl_proxy_marshal_flags(
			as_proxy(p.wl_display),
			1,
			&wl_registry_interface,
			1,
			0,
			rawptr(nil),
		),
	)
	if p.wl_registry == nil {
		debug_report(.Error, .Wayland, "failed to create wl_registry")
		return -1
	}
	wl_proxy_add_listener(as_proxy(p.wl_registry), rawptr(&g_registry_listener), nil)

	wl_roundtrip(p.wl_display)

	if p.wl_compositor == nil || p.wl_shm == nil || p.wl_xdg_wm_base == nil {
		debug_report(
			.Error,
			.Wayland,
			"compositor is missing required globals (wl_compositor/wl_shm/xdg_wm_base)",
		)
		return -1
	}
	p.cursor_surface = wl_compositor_create_surface(p.wl_compositor)

	max_scale: i32 = 1
	for o in p.wl_outputs {
		if o.scale > max_scale {max_scale = o.scale}
	}
	p.wl_cursor_size = 24 * max_scale
	if wl_cursor_theme_load != nil {
		p.wl_cursor_theme = wl_cursor_theme_load(nil, p.wl_cursor_size, p.wl_shm)
	}

	wl_ensure_data_device()

	// Second roundtrip delivers seat capabilities, output and data-device events.
	wl_roundtrip(p.wl_display)

	wl_pipe_cloexec(&p.wl_event_wait_stop)
	return 0
}

wayland_deinit :: proc() {
	p := &info.platform
	if p.wl_windows != nil && len(p.wl_windows) > 0 {
		pairs := make([dynamic]Wl_Window_Pair, context.temp_allocator)
		for surf, w in p.wl_windows {append(&pairs, Wl_Window_Pair{surf, w})}
		for pr in pairs {
			if p.wl_windows[pr.surface] == pr.win {wl_window_close(pr.win)}
		}
	}
	if p.wl_data_source !=
	   nil {wl_data_source_destroy(p.wl_data_source); p.wl_data_source = nil}
	if p.wl_pending_offer != nil &&
	   p.wl_pending_offer != p.wl_data_offer &&
	   p.wl_pending_offer != p.wl_dnd_offer {
		wl_data_offer_destroy(p.wl_pending_offer)
	}
	p.wl_pending_offer = nil
	if p.wl_data_offer != nil {wl_data_offer_destroy(p.wl_data_offer); p.wl_data_offer = nil}
	if p.wl_data_device != nil {
		wl_proxy_destroy(as_proxy(p.wl_data_device))
		p.wl_data_device = nil
	}
	if p.wl_dnd_offer != nil {wl_data_offer_destroy(p.wl_dnd_offer); p.wl_dnd_offer = nil}
	if p.wl_pointer != nil {wl_proxy_destroy(as_proxy(p.wl_pointer)); p.wl_pointer = nil}
	if p.wl_keyboard != nil {wl_proxy_destroy(as_proxy(p.wl_keyboard)); p.wl_keyboard = nil}
	wl_pen_destroy_seat_objects()
	if p.wl_seat != nil {wl_proxy_destroy(as_proxy(p.wl_seat)); p.wl_seat = nil}
	if p.wl_touch != nil {wl_proxy_destroy(as_proxy(p.wl_touch)); p.wl_touch = nil}
	if p.wl_relative_pointer !=
	   nil {zwp_relative_pointer_destroy(p.wl_relative_pointer); p.wl_relative_pointer = nil; p.wl_relative_win = nil}
	wl_clear_mimes(p.wl_pending_mimes[:], &p.wl_pending_mime_count)
	wl_clear_mimes(p.wl_clip_mimes[:], &p.wl_clip_mime_count)
	wl_clear_mimes(p.wl_dnd_mimes[:], &p.wl_dnd_mime_count)
	if p.wl_touches != nil {delete(p.wl_touches); p.wl_touches = nil}
	if p.wl_tablets != nil {delete(p.wl_tablets); p.wl_tablets = nil}
	if p.wl_pens != nil {delete(p.wl_pens); p.wl_pens = nil}
	if p.wl_pads != nil {delete(p.wl_pads); p.wl_pads = nil}
	if p.wl_globals != nil {delete(p.wl_globals); p.wl_globals = nil}
	if p.wl_icon_sizes != nil {delete(p.wl_icon_sizes); p.wl_icon_sizes = nil}

	if p.wl_xkb_state != nil {xkb_state_unref(p.wl_xkb_state); p.wl_xkb_state = nil}
	if p.wl_xkb_keymap != nil {xkb_keymap_unref(p.wl_xkb_keymap); p.wl_xkb_keymap = nil}
	if p.wl_xkb_context != nil {xkb_context_unref(p.wl_xkb_context); p.wl_xkb_context = nil}
	if p.wl_keymap_data != nil {
		posix.munmap(p.wl_keymap_data, c.size_t(p.wl_keymap_size))
		p.wl_keymap_data = nil
	}

	if p.wl_cursor_theme !=
	   nil {wl_cursor_theme_destroy(p.wl_cursor_theme); p.wl_cursor_theme = nil}

	for o in p.wl_outputs {
		if o.xdg_output != nil {zxdg_output_destroy(o.xdg_output); o.xdg_output = nil}
		if o.proxy != nil {wl_output_release(o.proxy)}
		free(o)
	}
	delete(p.wl_outputs)
	if p.wl_windows != nil {delete(p.wl_windows); p.wl_windows = nil}

	if p.wl_decoration_manager != nil {
		_ = wl_proxy_marshal_flags(
			as_proxy(p.wl_decoration_manager),
			0,
			nil,
			wl_proxy_get_version(as_proxy(p.wl_decoration_manager)),
			WL_MARSHAL_FLAG_DESTROY,
		)
		p.wl_decoration_manager = nil
	}
	for req in p.wl_activation_requests {
		if req != nil {
			if req.token != nil {xdg_activation_token_destroy(req.token)}
			free(req)
		}
	}
	delete(p.wl_activation_requests)
	if p.wl_icon_manager !=
	   nil {_ = wl_proxy_marshal_flags(as_proxy(p.wl_icon_manager), 0, nil, wl_proxy_get_version(as_proxy(p.wl_icon_manager)), WL_MARSHAL_FLAG_DESTROY); p.wl_icon_manager = nil}
	if p.wl_activation !=
	   nil {_ = wl_proxy_marshal_flags(as_proxy(p.wl_activation), 0, nil, wl_proxy_get_version(as_proxy(p.wl_activation)), WL_MARSHAL_FLAG_DESTROY); p.wl_activation = nil}
	if p.wl_pointer_warp !=
	   nil {_ = wl_proxy_marshal_flags(as_proxy(p.wl_pointer_warp), 0, nil, wl_proxy_get_version(as_proxy(p.wl_pointer_warp)), WL_MARSHAL_FLAG_DESTROY); p.wl_pointer_warp = nil}
	if p.wl_relative_pointer_manager !=
	   nil {_ = wl_proxy_marshal_flags(as_proxy(p.wl_relative_pointer_manager), 0, nil, wl_proxy_get_version(as_proxy(p.wl_relative_pointer_manager)), WL_MARSHAL_FLAG_DESTROY); p.wl_relative_pointer_manager = nil}
	if p.wl_pointer_constraints !=
	   nil {_ = wl_proxy_marshal_flags(as_proxy(p.wl_pointer_constraints), 0, nil, wl_proxy_get_version(as_proxy(p.wl_pointer_constraints)), WL_MARSHAL_FLAG_DESTROY); p.wl_pointer_constraints = nil}
	if p.wl_xdg_output_manager !=
	   nil {_ = wl_proxy_marshal_flags(as_proxy(p.wl_xdg_output_manager), 0, nil, wl_proxy_get_version(as_proxy(p.wl_xdg_output_manager)), WL_MARSHAL_FLAG_DESTROY); p.wl_xdg_output_manager = nil}
	if p.wl_fractional_manager !=
	   nil {_ = wl_proxy_marshal_flags(as_proxy(p.wl_fractional_manager), 0, nil, wl_proxy_get_version(as_proxy(p.wl_fractional_manager)), WL_MARSHAL_FLAG_DESTROY); p.wl_fractional_manager = nil}
	if p.wl_tablet_manager != nil {zwp_tablet_manager_destroy(p.wl_tablet_manager); p.wl_tablet_manager = nil}
	if p.wl_xdg_wm_base !=
	   nil {wl_proxy_destroy(as_proxy(p.wl_xdg_wm_base)); p.wl_xdg_wm_base = nil}
	if p.wl_shm != nil {wl_proxy_destroy(as_proxy(p.wl_shm)); p.wl_shm = nil}
	if p.cursor_surface != nil {wl_surface_destroy(p.cursor_surface); p.cursor_surface = nil}
	if p.wl_compositor !=
	   nil {wl_proxy_destroy(as_proxy(p.wl_compositor)); p.wl_compositor = nil}
	if p.wl_registry != nil {wl_proxy_destroy(as_proxy(p.wl_registry)); p.wl_registry = nil}
	if p.wl_libdecor != nil {
		if libdecor_unref != nil {libdecor_unref(p.wl_libdecor)}
		p.wl_libdecor = nil
	}
	if p.wl_libdecor_active || libdecor_loaded {
		libdecor_unload()
		p.wl_libdecor_active = false
	}
	if p.wl_egl_display != nil {
		egl.Terminate(p.wl_egl_display)
		p.wl_egl_display = nil
	}
	if p.wl_display != nil {wl_display_disconnect(p.wl_display); p.wl_display = nil}

	destroy_transfer_data(p.wl_selection)
	p.wl_selection = {}
	if p.wl_event_wait_stop[0] != 0 {posix.close(p.wl_event_wait_stop[0])}
	if p.wl_event_wait_stop[1] != 0 {posix.close(p.wl_event_wait_stop[1])}
	p.wl_event_wait_stop = {}
	p.wl_egl_display = nil
}

// ---------------------------------------------------------------------------
// Window
// ---------------------------------------------------------------------------

wl_create_window :: proc(name: string, flags: Window_Flags, win: ^Window) -> ^Window {
	p := &info.platform
	ws := &win.src
	if p.wl_compositor == nil || p.wl_xdg_wm_base == nil {return nil}

	ws.wl_scale = 1
	ws.wl_scale_f = 1
	ws.wl_released = {true, true}
	ws.wl_expect_gl = .OpenGL in flags || .EGL in flags
	ws.wl_surface = wl_compositor_create_surface(p.wl_compositor)
	if ws.wl_surface == nil {return nil}
	p.wl_windows[ws.wl_surface] = win
	if p.wl_fractional_manager != nil {
		ws.wl_frac_obj = wp_fractional_scale_manager_get(p.wl_fractional_manager, ws.wl_surface)
		if ws.wl_frac_obj != nil {
			wl_proxy_add_listener(
				as_proxy(ws.wl_frac_obj),
				rawptr(&g_fractional_listener),
				rawptr(win),
			)
		}
	}

	title := strings.clone_to_cstring(name, context.temp_allocator)
	app_id := strings.clone_to_cstring(p.class_name, context.temp_allocator)

	// Decoration selection: xdg-decoration when the compositor offers it,
	// otherwise (or when explicitly requested) libdecor client-side decorations.
	use_libdecor := false
	if p.wl_decoration_manager == nil || p.wl_libdecor_requested {
		use_libdecor = wl_libdecor_init()
	}
	if use_libdecor {
		ws.wl_libdecor_frame = libdecor_decorate(
			p.wl_libdecor,
			ws.wl_surface,
			&g_libdecor_frame_interface,
			rawptr(win),
		)
		if ws.wl_libdecor_frame != nil {
			if libdecor_frame_set_title !=
			   nil {libdecor_frame_set_title(ws.wl_libdecor_frame, title)}
			if libdecor_frame_set_app_id !=
			   nil {libdecor_frame_set_app_id(ws.wl_libdecor_frame, app_id)}
			if libdecor_frame_set_capabilities != nil {
				libdecor_frame_set_capabilities(
					ws.wl_libdecor_frame,
					LIBDECOR_ACTION_MOVE |
					LIBDECOR_ACTION_RESIZE |
					LIBDECOR_ACTION_MINIMIZE |
					LIBDECOR_ACTION_FULLSCREEN |
					LIBDECOR_ACTION_CLOSE,
				)
			}
			if .NoBorder in flags && libdecor_frame_set_visibility != nil {
				libdecor_frame_set_visibility(ws.wl_libdecor_frame, false)
			}
			ws.wl_pending_w, ws.wl_pending_h = win.w, win.h
			if libdecor_frame_map != nil {libdecor_frame_map(ws.wl_libdecor_frame)}
			return win
		}
	}

	ws.wl_xdg_surface = xdg_wm_base_get_xdg_surface(p.wl_xdg_wm_base, ws.wl_surface)
	if ws.wl_xdg_surface == nil {
		if ws.wl_frac_obj != nil {wp_fractional_scale_destroy(ws.wl_frac_obj); ws.wl_frac_obj = nil}
		delete_key(&p.wl_windows, ws.wl_surface)
		wl_surface_destroy(ws.wl_surface)
		ws.wl_surface = nil
		return nil
	}
	wl_proxy_add_listener(
		as_proxy(ws.wl_xdg_surface),
		rawptr(&g_xdg_surface_listener),
		rawptr(win),
	)

	ws.wl_xdg_toplevel = xdg_surface_get_toplevel(ws.wl_xdg_surface)
	if ws.wl_xdg_toplevel == nil {
		xdg_surface_destroy(ws.wl_xdg_surface)
		ws.wl_xdg_surface = nil
		if ws.wl_frac_obj != nil {wp_fractional_scale_destroy(ws.wl_frac_obj); ws.wl_frac_obj = nil}
		delete_key(&p.wl_windows, ws.wl_surface)
		wl_surface_destroy(ws.wl_surface)
		ws.wl_surface = nil
		return nil
	}
	wl_proxy_add_listener(
		as_proxy(ws.wl_xdg_toplevel),
		rawptr(&g_xdg_toplevel_listener),
		rawptr(win),
	)
	wl_proxy_add_listener(as_proxy(ws.wl_surface), rawptr(&g_surface_listener), rawptr(win))

	xdg_toplevel_set_title(ws.wl_xdg_toplevel, title)
	xdg_toplevel_set_app_id(ws.wl_xdg_toplevel, app_id)

	if p.wl_decoration_manager != nil {
		ws.wl_decoration = zxdg_decoration_manager_get_toplevel_decoration(
			p.wl_decoration_manager,
			ws.wl_xdg_toplevel,
		)
		if ws.wl_decoration != nil {
			wl_proxy_add_listener(
				as_proxy(ws.wl_decoration),
				rawptr(&g_decoration_listener),
				rawptr(win),
			)
			if .NoBorder in flags {
				ws.wl_decoration_mode = ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE
				zxdg_toplevel_decoration_set_mode(
					ws.wl_decoration,
					ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE,
				)
			} else {
				ws.wl_decoration_mode = ZXDG_TOPLEVEL_DECORATION_V1_MODE_SERVER_SIDE
				zxdg_toplevel_decoration_set_mode(
					ws.wl_decoration,
					ZXDG_TOPLEVEL_DECORATION_V1_MODE_SERVER_SIDE,
				)
			}
		}
	}

	ws.wl_pending_w, ws.wl_pending_h = win.w, win.h
	wl_surface_commit(ws.wl_surface)
	if !p.wl_dispatching {
		for _ in 0 ..< 100 {
			if ws.wl_configured {break}
			if wl_check_display_error(p.wl_display) {break}
			wl_wait_for_event(5)
		}
	}
	return win
}

@(private = "file")
wl_detach_window_context :: proc(win: ^Window) {
	ws := &win.src
	ctx := ws.gl_context
	if ctx == nil {return}
	ws.gl_context = nil
	p := &info.platform
	shared := false
	for _, w in p.wl_windows {
		if w != win && w.src.gl_context == ctx {shared = true; break}
	}
	if !shared {
		if ctx.kind == .EGL {wl_delete_context_egl(ctx)} else {free(ctx)}
		return
	}
	for i in 0 ..< len(ctx.wl_surfaces) {
		if ctx.wl_surfaces[i].win == win {
			e := ctx.wl_surfaces[i]
			if e.surface != nil {egl.DestroySurface(ctx.egl_display, e.surface)}
			if e.egl_window != nil {wl_egl_window_destroy(e.egl_window)}
			ordered_remove(&ctx.wl_surfaces, i)
			if ctx.egl_surface == e.surface {
				if len(ctx.wl_surfaces) > 0 {
					ctx.egl_surface = ctx.wl_surfaces[0].surface
					ctx.wl_egl_window = ctx.wl_surfaces[0].egl_window
				} else {
					ctx.egl_surface = nil
					ctx.wl_egl_window = nil
				}
			}
			break
		}
	}
}

wl_window_close :: proc(win: ^Window) {
	p := &info.platform
	ws := &win.src
	wl_detach_window_context(win)
	if p.wl_focus_window == win {p.wl_focus_window = nil}
	if p.wl_pointer_inside == win {
		p.wl_pointer_inside = nil
		p.wl_axis_cont = {}
		p.wl_axis_disc = {}
	}
	if p.wl_dnd_win == win {p.wl_dnd_win = nil}
	if p.wl_relative_win == win && p.wl_relative_pointer != nil {
		zwp_relative_pointer_destroy(p.wl_relative_pointer)
		p.wl_relative_pointer = nil
		p.wl_relative_win = nil
	}
	for i := len(p.wl_touches) - 1; i >= 0; i -= 1 {
		if p.wl_touches[i].win == win {ordered_remove(&p.wl_touches, i)}
	}
	wl_pen_window_destroyed(win)
	for req in p.wl_activation_requests {
		if req != nil && req.surface == ws.wl_surface {req.surface = nil}
	}
	if ws.wl_locked_pointer !=
	   nil {zwp_locked_pointer_destroy(ws.wl_locked_pointer); ws.wl_locked_pointer = nil}
	if ws.wl_icon != nil {xdg_toplevel_icon_destroy(ws.wl_icon); ws.wl_icon = nil}
	if ws.wl_icon_buffer != nil {
		wl_destroy_buffer(ws.wl_icon_buffer, ws.wl_icon_data, ws.wl_icon_size)
		ws.wl_icon_buffer, ws.wl_icon_data, ws.wl_icon_size = nil, nil, 0
	}
	wl_destroy_window_buffer(win, false)
	wl_destroy_window_buffer(win, true)
	ws.wl_buffer_w, ws.wl_buffer_h = 0, 0
	ws.wl_frame_pending = false
	ws.wl_pending_commit = false
	ws.wl_ack_pending = false
	ws.wl_ack_serial = 0
	ws.wl_resizing = false
	if ws.wl_frac_obj != nil {wp_fractional_scale_destroy(ws.wl_frac_obj); ws.wl_frac_obj = nil}
	if ws.wl_libdecor_frame != nil {
		if libdecor_frame_unref != nil {libdecor_frame_unref(ws.wl_libdecor_frame)}
		ws.wl_libdecor_frame = nil
	}
	if ws.wl_decoration !=
	   nil {zxdg_toplevel_decoration_destroy(ws.wl_decoration); ws.wl_decoration = nil}
	ws.wl_decoration_mode = 0
	if ws.wl_xdg_toplevel !=
	   nil {xdg_toplevel_destroy(ws.wl_xdg_toplevel); ws.wl_xdg_toplevel = nil}
	if ws.wl_xdg_surface !=
	   nil {xdg_surface_destroy(ws.wl_xdg_surface); ws.wl_xdg_surface = nil}
	if ws.wl_surface != nil {
		delete_key(&p.wl_windows, ws.wl_surface)
		wl_surface_destroy(ws.wl_surface)
		ws.wl_surface = nil
	}
}
// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

wl_poll_events :: proc() {
	reset_prev_state()
	p := &info.platform
	d := p.wl_display
	if d == nil {return}
	if wl_check_display_error(d) {return}
	wl_flush_pending_acks()

	// Let libdecor process its own queue first
	if p.wl_libdecor != nil {wl_libdecor_dispatch(0)}

	wl_flush(d)

	for {
		for wl_display_prepare_read(d) != 0 {
			r := wl_dispatch_pending(d)
			if r > 0 {
				if p.wl_libdecor != nil {wl_libdecor_dispatch(0)}
				return
			}
			if r < 0 {return}
		}

		fds := posix.pollfd {
			fd     = posix.FD(wl_display_get_fd(d)),
			events = {.IN},
		}
		n := posix.poll(&fds, 1, 0)
		if n == 0 {
			wl_display_cancel_read(d)
			return
		}
		if n < 0 {
			wl_display_cancel_read(d)
			return
		}

		if .IN in fds.revents {
			wl_display_read_events(d)
			r := wl_dispatch_pending(d)
			if r > 0 {
				if p.wl_libdecor != nil {wl_libdecor_dispatch(0)}
				return
			}
			if r < 0 {return}
		} else {
			// Compositor is gone
			wl_display_cancel_read(d)
			return
		}
	}
}

wl_wait_for_event :: proc(wait_ms: i32) {
	p := &info.platform
	d := p.wl_display
	if d == nil {return}
	wl_flush_pending_acks()
	if wait_ms == 0 {return}
	if wl_check_display_error(d) {return}

	if p.wl_event_wait_stop[0] == 0 && p.wl_event_wait_stop[1] == 0 {
		wl_pipe_cloexec(&p.wl_event_wait_stop)
	}

	wl_flush(d)
	for wl_display_prepare_read(d) != 0 {
		if wl_dispatch_pending(d) == -1 {return}
	}

	fds: [3]posix.pollfd
	fds[0] = {fd = posix.FD(wl_display_get_fd(d)), events = {.IN}}
	nfds: posix.nfds_t = 1
	stop_idx: int = -1
	if !(p.wl_event_wait_stop[0] == 0 && p.wl_event_wait_stop[1] == 0) {
		stop_idx = 1
		fds[1] = {fd = p.wl_event_wait_stop[0], events = {.IN}}
		nfds = 2
	}
	if p.wl_libdecor != nil && libdecor_get_fd != nil {
		lfd := libdecor_get_fd(p.wl_libdecor)
		if lfd >= 0 && posix.FD(lfd) != fds[0].fd {
			fds[nfds] = {fd = posix.FD(lfd), events = {.IN}}
			nfds += 1
		}
	}

	n := posix.poll(&fds[0], nfds, c.int(wait_ms))

	if n > 0 && .IN in fds[0].revents {
		wl_display_read_events(d)
	} else {
		wl_display_cancel_read(d)
	}
	if n >= 0 {wl_dispatch_pending(d)}
	if p.wl_libdecor != nil {wl_libdecor_dispatch(0)}

	if stop_idx >= 0 && n > 0 && .IN in fds[stop_idx].revents {
		buf: [64]u8
		posix.read(p.wl_event_wait_stop[0], &buf[0], len(buf))
		p.wl_stop_flag = false
	}
}

wl_stop_check_events :: proc() {
	p := &info.platform
	p.wl_stop_flag = true
	if p.wl_event_wait_stop[0] == 0 && p.wl_event_wait_stop[1] == 0 {
		wl_pipe_cloexec(&p.wl_event_wait_stop)
	}
	if p.wl_event_wait_stop[1] != 0 {
		byte: u8 = 0
		posix.write(p.wl_event_wait_stop[1], &byte, 1)
	}
}

// ---------------------------------------------------------------------------
// Window operations
// ---------------------------------------------------------------------------

wl_window_show :: proc(win: ^Window) {
	ws := &win.src
	if ws.wl_surface == nil {return}
	ws.wl_hidden = false
	if ws.gl_context != nil {
		if ws.wl_configured || ws.wl_libdecor_frame != nil || ws.wl_xdg_surface == nil {
			wl_surface_commit(ws.wl_surface)
		}
		return
	}
	if !ws.wl_configured && ws.wl_libdecor_frame == nil && ws.wl_xdg_surface != nil {
		return
	}
	wl_ensure_window_buffer(win, win.w, win.h)
	wl_window_commit_buffer(win)
}

wl_window_hide :: proc(win: ^Window) {
	ws := &win.src
	if ws.wl_surface == nil {return}
	ws.wl_pending_commit = false
	wl_surface_attach(ws.wl_surface, nil, 0, 0)
	wl_surface_commit(ws.wl_surface)
	ws.wl_hidden = true
	ws.wl_mapped = false
}

wl_window_move :: proc(win: ^Window, x, y: i32) {
	// nop
}

wl_window_resize :: proc(win: ^Window, w, h: i32) {
	ws := &win.src
	if w <= 0 || h <= 0 {return}
	// Drain configures sent before this resize so their suggested size cannot
	// overwrite the size the caller asked for.
	if ws.wl_libdecor_frame != nil {
		if !info.platform.wl_dispatching {wl_libdecor_dispatch(0)}
	} else if info.platform.wl_display != nil && !info.platform.wl_dispatching {
		d := info.platform.wl_display
		wl_flush(d)
		for _ in 0 ..< 1000 {
			if wl_display_prepare_read(d) == 0 {
				wl_display_cancel_read(d)
				break
			}
			if wl_dispatch_pending(d) < 0 {break}
		}
	}
	win.w, win.h = w, h
	ws.wl_pending_w, ws.wl_pending_h = w, h
	scale := wl_scale_int(win)
	if ew := wl_win_egl_window(win); ew != nil {
		wl_egl_window_resize(ew, w * scale, h * scale, 0, 0)
	}
	if .NoResize in win.internal.flags {
		if ws.wl_libdecor_frame != nil && libdecor_frame_set_min_content_size != nil {
			libdecor_frame_set_min_content_size(ws.wl_libdecor_frame, w, h)
			libdecor_frame_set_max_content_size(ws.wl_libdecor_frame, w, h)
		} else if ws.wl_xdg_toplevel != nil {
			xdg_toplevel_set_min_size(ws.wl_xdg_toplevel, w, h)
			xdg_toplevel_set_max_size(ws.wl_xdg_toplevel, w, h)
		}
	}
	if ws.gl_context == nil {
		wl_ensure_window_buffer(win, w, h)
	}
	if ws.wl_libdecor_frame != nil &&
	   libdecor_state_new != nil &&
	   libdecor_frame_commit != nil {
		state := libdecor_state_new(w, h)
		if state != nil {
			libdecor_frame_commit(ws.wl_libdecor_frame, state, nil)
			if libdecor_state_free != nil {libdecor_state_free(state)}
		}
	}
	if ws.gl_context == nil {
		if ws.wl_configured || ws.wl_libdecor_frame != nil || ws.wl_xdg_surface == nil {
			wl_window_commit_buffer(win)
		}
	} else if ws.wl_surface != nil {
		wl_surface_commit(ws.wl_surface)
	}
}

wl_window_set_aspect_ratio :: proc(win: ^Window, w, h: i32) {
	// nop
}

wl_window_set_min_size :: proc(win: ^Window, w, h: i32) {
	if win.src.wl_libdecor_frame != nil && libdecor_frame_set_min_content_size != nil {
		libdecor_frame_set_min_content_size(win.src.wl_libdecor_frame, w, h)
	} else if win.src.wl_xdg_toplevel != nil {
		xdg_toplevel_set_min_size(win.src.wl_xdg_toplevel, w, h)
	}
}

wl_window_set_max_size :: proc(win: ^Window, w, h: i32) {
	if win.src.wl_libdecor_frame != nil && libdecor_frame_set_max_content_size != nil {
		libdecor_frame_set_max_content_size(win.src.wl_libdecor_frame, w, h)
	} else if win.src.wl_xdg_toplevel != nil {
		xdg_toplevel_set_max_size(win.src.wl_xdg_toplevel, w, h)
	}
}

wl_toplevel :: proc(win: ^Window) -> ^Xdg_Toplevel {
	ws := &win.src
	if ws.wl_xdg_toplevel != nil {return ws.wl_xdg_toplevel}
	if ws.wl_libdecor_frame != nil && libdecor_frame_get_xdg_toplevel != nil {
		return libdecor_frame_get_xdg_toplevel(ws.wl_libdecor_frame)
	}
	return nil
}

wl_window_maximize :: proc(win: ^Window) {
	ws := &win.src
	if ws.wl_libdecor_frame != nil && libdecor_frame_set_maximized != nil {
		libdecor_frame_set_maximized(ws.wl_libdecor_frame)
		return
	}
	if tl := wl_toplevel(win); tl != nil {xdg_toplevel_set_maximized(tl)}
}

wl_window_minimize :: proc(win: ^Window) {
	ws := &win.src
	if ws.wl_maximized || .Maximize in win.internal.flags {return}
	win.internal.old_x, win.internal.old_y = win.x, win.y
	win.internal.old_w, win.internal.old_h = win.w, win.h
	if ws.wl_libdecor_frame != nil && libdecor_frame_set_minimized != nil {
		libdecor_frame_set_minimized(ws.wl_libdecor_frame)
	} else if tl := wl_toplevel(win); tl != nil {
		xdg_toplevel_set_minimized(tl)
	} else {
		return
	}
	if !ws.wl_wm_caps_set || (ws.wl_wm_caps & (1 << 3)) != 0 {
		ws.wl_minimized = true
	}
}

wl_window_restore :: proc(win: ^Window) {
	ws := &win.src
	if ws.wl_libdecor_frame != nil {
		if ws.wl_fullscreen && libdecor_frame_unset_fullscreen != nil {
			libdecor_frame_unset_fullscreen(ws.wl_libdecor_frame)
		}
		if libdecor_frame_unset_maximized != nil {
			libdecor_frame_unset_maximized(ws.wl_libdecor_frame)
		}
		ws.wl_minimized = false
		ws.wl_suspended = false
		return
	}
	tl := wl_toplevel(win)
	if tl == nil {return}
	if ws.wl_fullscreen {xdg_toplevel_unset_fullscreen(tl)}
	xdg_toplevel_unset_maximized(tl)
	ws.wl_minimized = false
	ws.wl_suspended = false
}

wl_window_focus :: proc(win: ^Window) {
	// xdg_activation lets the compositor grant focus/raise if it allows it.
	wl_request_activation(win)
}

wl_window_raise :: proc(win: ^Window) {
	wl_request_activation(win)
}

wl_window_set_fullscreen :: proc(win: ^Window, fullscreen: bool) {
	ws := &win.src
	if ws.wl_libdecor_frame != nil {
		if fullscreen {
			if libdecor_frame_set_fullscreen != nil {
				libdecor_frame_set_fullscreen(ws.wl_libdecor_frame, nil)
			}
		} else if libdecor_frame_unset_fullscreen != nil {
			libdecor_frame_unset_fullscreen(ws.wl_libdecor_frame)
		}
		return
	}
	if ws.wl_xdg_toplevel == nil {return}
	if fullscreen {
		xdg_toplevel_set_fullscreen(ws.wl_xdg_toplevel, nil)
	} else {
		xdg_toplevel_unset_fullscreen(ws.wl_xdg_toplevel)
	}
}

wl_window_set_floating :: proc(win: ^Window, floating: bool) {
	// No equivalent in xdg-shell; the compositor decides stacking policy.
	debug_report(.Warning, .Platform, "window_set_floating is not supported on Wayland")
}

wl_window_set_opacity :: proc(win: ^Window, opacity: u8) {
	// Per-window opacity has no core Wayland equivalent.
	debug_report(.Warning, .Platform, "window_set_opacity is not supported on Wayland")
}

wl_window_set_border :: proc(win: ^Window, border: bool) {
	ws := &win.src
	if ws.wl_libdecor_frame != nil {
		if libdecor_frame_set_visibility != nil {
			libdecor_frame_set_visibility(ws.wl_libdecor_frame, border)
		}
		return
	}
	if ws.wl_decoration == nil {return}
	ws.wl_decoration_mode = border ? ZXDG_TOPLEVEL_DECORATION_V1_MODE_SERVER_SIDE : ZXDG_TOPLEVEL_DECORATION_V1_MODE_CLIENT_SIDE
	zxdg_toplevel_decoration_set_mode(
		ws.wl_decoration,
		ws.wl_decoration_mode,
	)
}

wl_window_set_title :: proc(win: ^Window, name: string) {
	n := strings.clone_to_cstring(name, context.temp_allocator)
	if win.src.wl_libdecor_frame != nil {
		if libdecor_frame_set_title !=
		   nil {libdecor_frame_set_title(win.src.wl_libdecor_frame, n)}
		return
	}
	if win.src.wl_xdg_toplevel == nil {return}
	xdg_toplevel_set_title(win.src.wl_xdg_toplevel, n)
}

wl_window_set_dnd :: proc(win: ^Window, allow: bool) {
	// nop
}

wl_window_set_mouse_passthrough :: proc(win: ^Window, passthrough: bool) {
	ws := &win.src
	if ws.wl_surface == nil || info.platform.wl_compositor == nil {return}
	if passthrough {
		region := wl_compositor_create_region(info.platform.wl_compositor)
		if region != nil {
			wl_surface_set_input_region(ws.wl_surface, region)
			wl_region_destroy(region)
		} else {
			wl_surface_set_input_region(ws.wl_surface, nil)
		}
	} else {
		wl_surface_set_input_region(ws.wl_surface, nil)
	}
	wl_surface_commit(ws.wl_surface)
}

wl_window_set_icon_ex :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	type: Icon_Flags,
) -> bool {
	p := &info.platform
	ws := &win.src
	toplevel := ws.wl_xdg_toplevel
	if toplevel == nil &&
	   ws.wl_libdecor_frame != nil &&
	   libdecor_frame_get_xdg_toplevel != nil {
		toplevel = libdecor_frame_get_xdg_toplevel(ws.wl_libdecor_frame)
	}
	if p.wl_icon_manager == nil || toplevel == nil || data == nil || w <= 0 || h <= 0 {
		return false
	}
	if ws.wl_icon != nil {xdg_toplevel_icon_destroy(ws.wl_icon); ws.wl_icon = nil}
	if ws.wl_icon_buffer != nil {
		wl_destroy_buffer(ws.wl_icon_buffer, ws.wl_icon_data, ws.wl_icon_size)
		ws.wl_icon_buffer, ws.wl_icon_data, ws.wl_icon_size = nil, nil, 0
	}
	target := w
	if len(p.wl_icon_sizes) > 0 {
		best_ge: i32 = 0
		largest: i32 = 0
		exact := false
		for s in p.wl_icon_sizes {
			if s == w {exact = true; break}
			if s > largest {largest = s}
			if s > w && (best_ge == 0 || s < best_ge) {best_ge = s}
		}
		if !exact {
			if best_ge > 0 {target = best_ge} else if largest > 0 {target = largest}
		}
	}
	buf, pixels, size := wl_create_buffer(target, target, WL_SHM_FORMAT_ARGB8888)
	if buf == nil {return false}
	for y in 0 ..< int(target) {
		sy := i32(y) * h / target
		for x in 0 ..< int(target) {
			sx := i32(x) * w / target
			px: [4]u8
			read_pixel(raw_data(data), int(sy * w + sx), format, &px)
			a := u32(px[3])
			i := (y * int(target) + x) * 4
			// wl_shm ARGB8888 is premultiplied alpha (little-endian BGRA).
			pixels[i + 0] = u8(u32(px[2]) * a / 255)
			pixels[i + 1] = u8(u32(px[1]) * a / 255)
			pixels[i + 2] = u8(u32(px[0]) * a / 255)
			pixels[i + 3] = px[3]
		}
	}
	icon := xdg_toplevel_icon_manager_create_icon(p.wl_icon_manager)
	if icon == nil {
		wl_destroy_buffer(buf, pixels, size)
		return false
	}
	xdg_toplevel_icon_add_buffer(icon, buf, 1)
	xdg_toplevel_icon_manager_set_icon(p.wl_icon_manager, toplevel, icon)
	ws.wl_icon, ws.wl_icon_buffer, ws.wl_icon_data, ws.wl_icon_size = icon, buf, pixels, size
	return true
}

@(private = "file")
wl_prepare_cursor :: proc(mouse: ^Wayland_Mouse) {
	p := &info.platform
	if p.wl_compositor == nil {return}
	if p.cursor_surface == nil {
		p.cursor_surface = wl_compositor_create_surface(p.wl_compositor)
	}
	if p.cursor_surface == nil {return}

	if mouse == nil {
		p.wl_cursor_hidden = true
		p.wl_cursor_hot_x, p.wl_cursor_hot_y = 0, 0
		return
	}

	if mouse.buffer != nil {
		wl_surface_attach(p.cursor_surface, mouse.buffer, 0, 0)
		wl_surface_commit(p.cursor_surface)
		p.wl_cursor_hidden = false
		p.wl_cursor_hot_x, p.wl_cursor_hot_y = mouse.hot_x, mouse.hot_y
		return
	}

	if mouse.cursor != nil {
		cd := (^Wl_Cursor_Data)(mouse.cursor)
		if cd.image_count > 0 && cd.images[0] != nil && wl_cursor_image_get_buffer != nil {
			img := cd.images[0]
			buf := wl_cursor_image_get_buffer((^Wl_Cursor_Image)(img))
			wl_surface_attach(p.cursor_surface, buf, 0, 0)
			wl_surface_commit(p.cursor_surface)
			p.wl_cursor_hidden = false
			p.wl_cursor_hot_x, p.wl_cursor_hot_y = i32(img.hotspot_x), i32(img.hotspot_y)
		} else {
			p.wl_cursor_hidden = true
		}
	}
}

// Applies the prepared cursor image. Only valid with the enter serial, so it
// is a no-op unless the pointer is currently inside `win`.
wl_apply_cursor :: proc(win: ^Window) {
	p := &info.platform
	if p.wl_pointer == nil || win == nil || p.wl_pointer_inside != win {return}
	if p.wl_cursor_hidden || p.cursor_surface == nil {
		wl_pointer_set_cursor(p.wl_pointer, p.wl_pointer_serial, nil, 0, 0)
		return
	}
	wl_pointer_set_cursor(
		p.wl_pointer,
		p.wl_pointer_serial,
		p.cursor_surface,
		p.wl_cursor_hot_x,
		p.wl_cursor_hot_y,
	)
}

wl_set_cursor :: proc(win: ^Window, mouse: ^Wayland_Mouse) {
	wl_prepare_cursor(mouse)
	wl_apply_cursor(win)
}

wl_window_set_cursor :: proc(win: ^Window, mouse: ^Cursor) -> bool {
	if mouse == nil {return false}
	wl_set_cursor(win, (^Wayland_Mouse)(uintptr(mouse^)))
	return true
}

wl_create_cursor_standard :: proc(icon: Cursor_Shape) -> ^Cursor {
	p := &info.platform
	name := cursor_name(icon)
	cur: ^Wl_Cursor
	if p.wl_cursor_theme != nil && wl_cursor_theme_get_cursor != nil {
		cur = wl_cursor_theme_get_cursor(p.wl_cursor_theme, name)
		if cur == nil {cur = wl_cursor_theme_get_cursor(p.wl_cursor_theme, "default")}
	}
	m := new(Wayland_Mouse)
	m.cursor = cur
	out := new(Cursor)
	out^ = Cursor(uintptr(m))
	return out
}

@(private = "file")
cursor_name :: proc(icon: Cursor_Shape) -> cstring {
	switch icon {
	case .Normal, .Arrow:
		return "default"
	case .Ibeam:
		return "text"
	case .Crosshair:
		return "crosshair"
	case .PointingHand:
		return "pointer"
	case .ResizeEW:
		return "ew-resize"
	case .ResizeNS:
		return "ns-resize"
	case .ResizeNWSE:
		return "nwse-resize"
	case .ResizeNESW:
		return "nesw-resize"
	case .ResizeNW:
		return "nw-resize"
	case .ResizeN:
		return "n-resize"
	case .ResizeNE:
		return "ne-resize"
	case .ResizeE:
		return "e-resize"
	case .ResizeSE:
		return "se-resize"
	case .ResizeS:
		return "s-resize"
	case .ResizeSW:
		return "sw-resize"
	case .ResizeW:
		return "w-resize"
	case .ResizeAll:
		return "fleur"
	case .NotAllowed:
		return "not-allowed"
	case .Wait:
		return "wait"
	case .Progress:
		return "progress"
	case .Count:
		return "default"
	}
	return "default"
}

wl_create_cursor :: proc(data: []u8, w, h: i32, format: Format) -> ^Cursor {
	if data == nil || w <= 0 || h <= 0 {return nil}
	buf, pixels, size := wl_create_buffer(w, h, WL_SHM_FORMAT_ARGB8888)
	if buf == nil {return nil}
	for i in 0 ..< int(w * h) {
		px: [4]u8
		read_pixel(raw_data(data), i, format, &px)
		a := u32(px[3])
		// Wayland cursor buffers are premultiplied ARGB8888 (little-endian BGRA).
		pixels[i * 4 + 0] = u8((u32(px[2]) * a) / 255)
		pixels[i * 4 + 1] = u8((u32(px[1]) * a) / 255)
		pixels[i * 4 + 2] = u8((u32(px[0]) * a) / 255)
		pixels[i * 4 + 3] = u8(a)
	}
	m := new(Wayland_Mouse)
	m.buffer = buf
	m.data = pixels
	m.size = size
	m.width, m.height = w, h
	m.hot_x, m.hot_y = 0, 0
	m.owned = true
	out := new(Cursor)
	out^ = Cursor(uintptr(m))
	return out
}

wl_free_cursor :: proc(mouse: ^Cursor) {
	if mouse == nil {return}
	m := (^Wayland_Mouse)(uintptr(mouse^))
	if m == nil {return}
	if m.owned {
		wl_destroy_buffer(m.buffer, m.data, m.size)
	}
	free(m)
}

wl_window_move_cursor :: proc(win: ^Window, x, y: i32) {
	p := &info.platform
	if p.wl_pointer_warp == nil ||
	   p.wl_pointer == nil ||
	   win == nil ||
	   win.src.wl_surface == nil {
		return
	}
	serial := p.wl_enter_serial
	if serial == 0 {serial = p.wl_last_serial}
	wp_pointer_warp(
		p.wl_pointer_warp,
		win.src.wl_surface,
		p.wl_pointer,
		x * 256,
		y * 256,
		serial,
	)
}

wl_window_set_cursor_visible :: proc(win: ^Window, show: bool) {
	p := &info.platform
	if p.wl_pointer == nil || win == nil {return}
	p.wl_cursor_hidden = !show
	if show {
		if win.internal.mouse != nil {
			wl_set_cursor(win, (^Wayland_Mouse)(uintptr(win.internal.mouse^)))
		} else {
			wl_apply_cursor(win)
		}
	} else {
		wl_pointer_set_cursor(p.wl_pointer, p.wl_pointer_serial, nil, 0, 0)
	}
}

wl_window_flash :: proc(win: ^Window, request: Flash_Request) {
	// xdg_activation can request attention; compositors decide whether to honor it.
	switch request {
	case .Cancel:
	case .Briefly, .UntilFocused:
		wl_request_activation(win)
	}
}

wl_window_fetch_size :: proc(win: ^Window) {
	if win.src.wl_buffer_w > 0 {
		scale := wl_scale_int(win)
		win.w, win.h = win.src.wl_buffer_w / scale, win.src.wl_buffer_h / scale
	}
}

wl_window_mouse :: proc(win: ^Window, x, y: ^i32) -> bool {
	p := &info.platform
	if x != nil {x^ = i32(p.wl_pointer_x)}
	if y != nil {y^ = i32(p.wl_pointer_y)}
	return p.wl_pointer_inside == win
}

wl_get_global_mouse :: proc(x, y: ^i32) -> bool {
	// Wayland does not expose a global pointer position.
	return false
}

wl_window_capture_mouse :: proc(win: ^Window, state: bool) {
	p := &info.platform
	if p.wl_pointer_constraints == nil ||
	   p.wl_pointer == nil ||
	   win == nil ||
	   win.src.wl_surface == nil {
		return
	}
	ws := &win.src
	if state {
		if ws.wl_locked_pointer != nil {return}
		// ZWP_POINTER_CONSTRAINTS_V1_LIFETIME_PERSISTENT
		ws.wl_locked_pointer = zwp_pointer_constraints_lock_pointer(
			p.wl_pointer_constraints,
			ws.wl_surface,
			p.wl_pointer,
			2,
		)
		if ws.wl_locked_pointer != nil {
			wl_proxy_add_listener(
				as_proxy(ws.wl_locked_pointer),
				rawptr(&g_locked_pointer_listener),
				rawptr(win),
			)
			zwp_locked_pointer_set_hint(
				ws.wl_locked_pointer,
				i32(p.wl_pointer_x * 256),
				i32(p.wl_pointer_y * 256),
			)
		}
	} else if ws.wl_locked_pointer != nil {
		zwp_locked_pointer_destroy(ws.wl_locked_pointer)
		ws.wl_locked_pointer = nil
	}
}

wl_set_raw_mouse_mode :: proc(win: ^Window, state: bool) {
	p := &info.platform
	if p.wl_relative_pointer_manager == nil || p.wl_pointer == nil {return}
	if !state {
		if p.wl_relative_pointer != nil && (win == nil || p.wl_relative_win == win) {
			zwp_relative_pointer_destroy(p.wl_relative_pointer)
			p.wl_relative_pointer = nil
			p.wl_relative_win = nil
		}
		return
	}
	if p.wl_relative_pointer != nil {
		p.wl_relative_win = win
		return
	}
	p.wl_relative_pointer = zwp_relative_pointer_manager_get(
		p.wl_relative_pointer_manager,
		p.wl_pointer,
	)
	p.wl_relative_win = win
	if p.wl_relative_pointer != nil {
		wl_proxy_add_listener(
			as_proxy(p.wl_relative_pointer),
			rawptr(&g_relative_pointer_listener),
			rawptr(win),
		)
	}
}

wl_window_is_hidden :: proc(win: ^Window) -> bool {
	ws := &win.src
	return ws.wl_hidden || !ws.wl_mapped
}

wl_window_is_minimized :: proc(win: ^Window) -> bool {
	return win.src.wl_minimized
}

wl_window_is_maximized :: proc(win: ^Window) -> bool {
	return win.src.wl_maximized
}

wl_window_is_floating :: proc(win: ^Window) -> bool {
	return .Floating in win.internal.flags
}

wl_window_get_monitor :: proc(win: ^Window) -> ^Monitor {
	if win.src.wl_output != nil {
		wl_poll_monitors()
		want := u64(uintptr(win.src.wl_output))
		for node := info.monitors.list.head; node != nil; node = node.next {
			if !node.disconnected && node.platform_id == want {return &node.mon}
		}
	}
	center_x := win.x + win.w / 2
	center_y := win.y + win.h / 2
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected {continue}
		m := &node.mon
		if center_x >= m.x &&
		   center_x < m.x + m.mode.w &&
		   center_y >= m.y &&
		   center_y < m.y + m.mode.h {
			return m
		}
	}
	return primary_monitor()
}

// ---------------------------------------------------------------------------
// Clipboard
// ---------------------------------------------------------------------------

wl_write_clipboard :: proc(data: Transfer_Data) -> bool {
	p := &info.platform
	if p.wl_data_device == nil || p.wl_data_device_manager == nil {return false}
	destroy_transfer_data(p.wl_selection)
	p.wl_selection = clone_transfer_data(data)

	if p.wl_data_source != nil {wl_data_source_destroy(p.wl_data_source)}
	p.wl_data_source = wl_data_device_manager_create_data_source(p.wl_data_device_manager)
	if p.wl_data_source == nil {return false}
	wl_proxy_add_listener(as_proxy(p.wl_data_source), rawptr(&g_data_source_listener), nil)
	switch data.type {
	case .File, .URL:
		wl_data_source_offer(p.wl_data_source, "text/uri-list")
		wl_data_source_offer(p.wl_data_source, "text/plain;charset=utf-8")
	case .Image:
		wl_data_source_offer(p.wl_data_source, "image/png")
	case .Text, .Unknown, .None:
		wl_data_source_offer(p.wl_data_source, "text/plain;charset=utf-8")
		wl_data_source_offer(p.wl_data_source, "text/plain")
		wl_data_source_offer(p.wl_data_source, "UTF8_STRING")
	}
	wl_data_device_set_selection(p.wl_data_device, p.wl_data_source, p.wl_last_serial)
	wl_flush(p.wl_display)
	return true
}

wl_read_clipboard :: proc(requested: Transfer_Type) -> (Transfer_Data, bool) {
	p := &info.platform
	if len(p.wl_selection.data) > 0 &&
	   (requested == .None || requested == .Unknown || requested == p.wl_selection.type) {
		return clone_transfer_data(p.wl_selection), true
	}
	if p.wl_data_offer == nil {return {}, false}

	mimes := p.wl_clip_mimes[:]
	count := p.wl_clip_mime_count
	candidates: []string
	#partial switch requested {
	case .File, .URL:
		candidates = {"text/uri-list"}
	case .Image:
		candidates = {"image/png", "image/x-icon"}
	case:
		candidates = {"text/plain;charset=utf-8", "text/plain", "UTF8_STRING", "text/uri-list"}
	}
	index := -1
	for c in candidates {
		index = wl_mime_index(mimes, count, c)
		if index >= 0 {break}
	}
	if index < 0 && requested != .Text && requested != .None && requested != .Unknown {
		return {}, false
	}
	if index < 0 {return {}, false}

	actual := mimes[index]
	data_type: Transfer_Type = requested
	switch {
	case actual == "text/uri-list":
		data_type = .File
	case actual == "image/png" || actual == "image/x-icon":
		data_type = .Image
	case actual == "text/plain;charset=utf-8" || actual == "text/plain" || actual == "UTF8_STRING":
		data_type = .Text
	}
	mime := strings.clone_to_cstring(actual, context.temp_allocator)
	tmp := wl_receive_offer(p.wl_data_offer, mime, p.wl_last_serial)
	if len(tmp) == 0 {return {}, false}

	data := Transfer_Data {
		type = data_type,
		data = make([]u8, len(tmp)),
	}
	for i in 0 ..< len(tmp) {data.data[i] = u8(tmp[i])}
	return data, true
}

// ---------------------------------------------------------------------------
// Surfaces
// ---------------------------------------------------------------------------

wl_native_format :: proc() -> Format {return .BGRA8}

wl_window_create_surface_ptr :: proc(
	win: ^Window,
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	if data == nil || w <= 0 || h <= 0 {return false}
	surface.data = data
	surface.w, surface.h = w, h
	surface.format = format
	surface.native.wl_data = nil
	surface.native.wl_size = 0
	surface.native.wl_format = .BGRA8
	return true
}

wl_create_surface_ptr :: proc(
	data: []u8,
	w, h: i32,
	format: Format,
	surface: ^Surface,
) -> bool {
	return wl_window_create_surface_ptr(info.root, data, w, h, format, surface)
}

wl_window_blit_surface :: proc(win: ^Window, surface: ^Surface) {
	if surface == nil || win == nil {return}
	ws := &win.src
	wl_ensure_window_buffer(win, win.w, win.h)
	if ws.wl_buffer_w <= 0 {return}
	data, idx, ok := wl_acquire_write_buffer(win)
	if !ok || data == nil {return}
	bw, bh := int(ws.wl_buffer_w), int(ws.wl_buffer_h)
	scale := int(wl_scale_int(win))
	cw := min(win.w, surface.w)
	ch := min(win.h, surface.h)
	channels := int(layout(surface.format).channels)
	buf := data[:int(ws.wl_buffer_size)]
	if scale == 1 {
		for row in 0 ..< int(ch) {
			dst := buf[row * bw * 4:row * bw * 4 + int(cw) * 4]
			src := surface.data[row *
			int(surface.w) *
			channels:row * int(surface.w) * channels +
			int(cw) * channels]
			if surface.format == .BGRA8 && surface.convert_func == nil {
				copy(dst, src)
			} else {
				convert_image_data(dst, cw, 1, .BGRA8, src, surface.format, surface.convert_func)
			}
			// wl_shm ARGB8888 alpha is premultiplied.
			wl_premultiply_bgra(dst)
		}
	} else {
		row_tmp := make([]u8, int(cw) * 4, context.temp_allocator)
		for sy in 0 ..< int(ch) {
			src := surface.data[sy *
			int(surface.w) *
			channels:sy * int(surface.w) * channels +
			int(cw) * channels]
			if surface.format == .BGRA8 && surface.convert_func == nil {
				copy(row_tmp, src)
			} else {
				convert_image_data(row_tmp, cw, 1, .BGRA8, src, surface.format, surface.convert_func)
			}
			wl_premultiply_bgra(row_tmp)
			for dy in 0 ..< scale {
				y := sy * scale + dy
				if y >= bh {break}
				dst := buf[y * bw * 4:y * bw * 4 + bw * 4]
				for x in 0 ..< bw {
					sx := x / scale
					if sx >= int(cw) {break}
					copy(dst[x * 4:x * 4 + 4], row_tmp[sx * 4:sx * 4 + 4])
				}
			}
		}
	}
	if !ws.wl_configured && ws.wl_libdecor_frame == nil && ws.wl_xdg_surface != nil {
		ws.wl_active_b = idx
		return
	}
	wl_commit_swb(win, idx)
}

wl_surface_free_ptr :: proc(surface: ^Surface) {
	if surface.native.wl_data != nil {
		free(surface.native.wl_data)
		surface.native.wl_data = nil
	}
}

// ---------------------------------------------------------------------------
// Monitors
// ---------------------------------------------------------------------------

wl_poll_monitors :: proc() {
	p := &info.platform
	if p.wl_display == nil {return}

	snaps := make([dynamic]Wl_Monitor_Snap, context.temp_allocator)
	for n := info.monitors.list.head; n != nil; n = n.next {
		append(&snaps, Wl_Monitor_Snap{n, n.disconnected})
	}

	for o in p.wl_outputs {
		node: ^Monitor_Node
		for n := info.monitors.list.head; n != nil; n = n.next {
			if n.platform_id == u64(uintptr(o.proxy)) {node = n; break}
		}
		if node == nil {
			node = find_or_create_monitor_node()
			node.platform_id = u64(uintptr(o.proxy))
		}
		node.disconnected = false
		m := &node.mon
		m.node = node
		if o.has_logical && o.logical_w > 0 && o.logical_h > 0 && (o.done || o.xdg_done) {
			m.x, m.y = o.logical_x, o.logical_y
			m.mode.w, m.mode.h = o.logical_w, o.logical_h
			m.pixel_ratio = o.logical_w > 0 ? f32(o.w) / f32(o.logical_w) : f32(o.scale)
		} else {
			m.x, m.y = o.x, o.y
			m.mode.w, m.mode.h = o.w, o.h
			m.pixel_ratio = f32(o.scale)
		}
		m.mode.refresh_rate = o.refresh
		m.scale_x, m.scale_y = f32(o.scale), f32(o.scale)
		m.phys_w = f32(o.phys_w) / 25.4
		m.phys_h = f32(o.phys_h) / 25.4
		if o.xdg_name_len > 0 {
			for i in 0 ..< o.xdg_name_len {m.name[i] = o.xdg_name[i]}
			m.name[o.xdg_name_len] = 0
		} else {
			for i in 0 ..< o.name_len {m.name[i] = o.name[i]}
			m.name[o.name_len] = 0
		}
	}
	for n := info.monitors.list.head; n != nil; n = n.next {
		found := false
		for o in p.wl_outputs {
			if n.platform_id == u64(uintptr(o.proxy)) {found = true; break}
		}
		n.disconnected = !found
	}
	if len(p.wl_outputs) > 0 {
		keep_primary := info.monitors.primary != nil && !info.monitors.primary.disconnected
		if !keep_primary {
			for n := info.monitors.list.head; n != nil; n = n.next {
				if !n.disconnected {
					info.monitors.primary = n
					break
				}
			}
		}
	}

	for n := info.monitors.list.head; n != nil; n = n.next {
		was_disconnected := true
		seen := false
		for s in snaps {
			if s.node == n {
				was_disconnected = s.disconnected
				seen = true
				break
			}
		}
		was_connected := seen && !was_disconnected
		if was_connected && n.disconnected {
			monitor_callback(info.root, &n.mon, false)
		} else if !was_connected && !n.disconnected {
			monitor_callback(info.root, &n.mon, true)
		}
	}
}

wl_destroy_monitors :: proc() {
	node := info.monitors.list.head
	for node != nil {
		next := node.next
		if node.modes != nil {delete(node.modes[:node.mode_count])}
		free(node)
		node = next
	}
	info.monitors = {}
}

wl_monitor_workarea :: proc(mon: ^Monitor, x, y, width, height: ^i32) -> bool {
	if mon == nil {return false}
	if x != nil {x^ = mon.x}
	if y != nil {y^ = mon.y}
	if width != nil {width^ = mon.mode.w}
	if height != nil {height^ = mon.mode.h}
	return true
}

wl_monitor_get_modes :: proc(mon: ^Monitor, count: ^int) -> [^]Monitor_Mode {
	count^ = 0
	if mon == nil {return nil}
	modes := make([]Monitor_Mode, 1)
	modes[0] = mon.mode
	modes[0].red, modes[0].green, modes[0].blue = 8, 8, 8
	count^ = 1
	return raw_data(modes)
}

wl_monitor_get_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	// Wayland exposes no gamma control.
	return false
}

wl_monitor_set_gamma_ramp :: proc(mon: ^Monitor, ramp: ^Gamma_Ramp) -> bool {return false}
wl_monitor_set_gamma :: proc(mon: ^Monitor, gamma: f32) -> bool {return false}
wl_monitor_request_mode :: proc(
	mon: ^Monitor,
	mode: ^Monitor_Mode,
	request: Mode_Requests,
) -> bool {return false}
wl_monitor_set_mode :: proc(mon: ^Monitor, mode: ^Monitor_Mode) -> bool {return false}

// ---------------------------------------------------------------------------
// EGL
// ---------------------------------------------------------------------------

@(private = "file")
get_wl_egl_display :: proc() -> egl.Display {
	p := &info.platform
	if p.wl_egl_display != nil {return p.wl_egl_display}
	if p.wl_display == nil {return nil}
	d := egl.GetPlatformDisplay(.WAYLAND_KHR, rawptr(p.wl_display), nil)
	if d == nil {return nil}
	major, minor: i32
	if egl.Initialize(d, &major, &minor) == false {
		egl.Terminate(d)
		return nil
	}
	p.wl_egl_display = d
	return d
}

@(private = "file")
wl_win_egl_entry :: proc(win: ^Window) -> ^Wl_Egl_Win_Surface {
	if win == nil || win.src.gl_context == nil {return nil}
	ctx := win.src.gl_context
	for i in 0 ..< len(ctx.wl_surfaces) {
		if ctx.wl_surfaces[i].win == win {return &ctx.wl_surfaces[i]}
	}
	return nil
}

@(private = "file")
wl_win_egl_window :: proc(win: ^Window) -> rawptr {
	e := wl_win_egl_entry(win)
	return e != nil ? e.egl_window : nil
}

@(private = "file")
wl_win_egl_surface :: proc(win: ^Window) -> egl.Surface {
	e := wl_win_egl_entry(win)
	if e != nil {return e.surface}
	if win != nil && win.src.gl_context != nil {return win.src.gl_context.egl_surface}
	return nil
}

wl_create_context_egl :: proc(hints: ^GL_Hints) -> ^GL_Context {
	d := get_wl_egl_display()
	if d == nil {return nil}
	h := hints
	if h == nil {
		dh := DEFAULT_GL_HINTS
		h = &dh
	}
	is_es := h.profile == .ES
	renderable: i32 = is_es ? egl.OPENGL_ES_BIT : egl.OPENGL_BIT
	config_attribs := [21]i32 {
		egl.SURFACE_TYPE, egl.WINDOW_BIT,
		egl.RENDERABLE_TYPE, renderable,
		egl.RED_SIZE, h.red,
		egl.GREEN_SIZE, h.green,
		egl.BLUE_SIZE, h.blue,
		egl.ALPHA_SIZE, h.alpha,
		egl.DEPTH_SIZE, h.depth,
		egl.STENCIL_SIZE, h.stencil,
		egl.SAMPLE_BUFFERS, h.samples > 0 ? 1 : 0,
		egl.SAMPLES, h.samples,
		egl.NONE,
	}
	config: egl.Config
	num: i32
	if egl.ChooseConfig(d, &config_attribs[0], &config, 1, &num) == false ||
	   num == 0 {return nil}

	if egl.BindAPI(is_es ? egl.OPENGL_ES_API : egl.OPENGL_API) == false {return nil}
	share_ctx: egl.Context = nil
	if h.share != nil && h.share.kind == .EGL {
		share_ctx = h.share.egl_context
	} else if h.share_egl != nil {
		share_ctx = transmute(egl.Context)h.share_egl
	}
	ctx_attribs := [7]i32 {
		egl.CONTEXT_MAJOR_VERSION, max(h.major, 1),
		egl.CONTEXT_MINOR_VERSION, h.minor,
		egl.NONE, 0, 0,
	}
	if is_es {
		ctx_attribs = [7]i32 {
			egl.CONTEXT_CLIENT_VERSION, max(h.major, 2),
			egl.CONTEXT_MINOR_VERSION, h.minor,
			egl.NONE, 0, 0,
		}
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

wl_delete_context_egl :: proc(ctx: ^GL_Context) {
	if ctx == nil {return}
	if ctx.egl_context != nil && egl.GetCurrentContext() == ctx.egl_context {
		egl.MakeCurrent(ctx.egl_display, nil, nil, nil)
	}
	had_entries := len(ctx.wl_surfaces) > 0
	for e in ctx.wl_surfaces {
		if e.surface != nil {egl.DestroySurface(ctx.egl_display, e.surface)}
		if e.egl_window != nil {wl_egl_window_destroy(e.egl_window)}
	}
	if ctx.wl_surfaces != nil {delete(ctx.wl_surfaces)}
	if !had_entries {
		if ctx.egl_surface != nil {egl.DestroySurface(ctx.egl_display, ctx.egl_surface)}
		if ctx.wl_egl_window != nil {wl_egl_window_destroy(ctx.wl_egl_window)}
	}
	if ctx.egl_context != nil {egl.DestroyContext(ctx.egl_display, ctx.egl_context)}
	free(ctx)
}

wl_window_set_context_egl :: proc(win: ^Window, ctx: ^GL_Context) -> bool {
	if win == nil {return false}
	if ctx == nil {
		if win.src.gl_context != nil {
			egl.MakeCurrent(win.src.gl_context.egl_display, nil, nil, nil)
		}
		win.src.gl_context = nil
		return true
	}
	if win.src.wl_surface == nil {return false}
	entry := wl_win_egl_entry_for(ctx, win)
	surf: egl.Surface
	ew: rawptr
	if entry == nil {
		scale := wl_scale_int(win)
		ew = wl_egl_window_create(win.src.wl_surface, win.w * scale, win.h * scale)
		if ew == nil {return false}
		surf = egl.CreateWindowSurface(
			ctx.egl_display,
			ctx.egl_config,
			egl.NativeWindowType(ew),
			nil,
		)
		if surf == nil {
			wl_egl_window_destroy(ew)
			return false
		}
		append(&ctx.wl_surfaces, Wl_Egl_Win_Surface{win = win, egl_window = ew, surface = surf})
	} else {
		ew, surf = entry.egl_window, entry.surface
	}
	ctx.wl_egl_window, ctx.egl_surface = ew, surf
	if egl.MakeCurrent(ctx.egl_display, surf, surf, ctx.egl_context) == false {
		return false
	}
	win.src.gl_context = ctx
	return true
}

@(private = "file")
wl_win_egl_entry_for :: proc(ctx: ^GL_Context, win: ^Window) -> ^Wl_Egl_Win_Surface {
	for i in 0 ..< len(ctx.wl_surfaces) {
		if ctx.wl_surfaces[i].win == win {return &ctx.wl_surfaces[i]}
	}
	return nil
}

wl_window_get_context_egl :: proc(win: ^Window) -> ^GL_Context {return win.src.gl_context}

wl_window_make_current_context_egl :: proc(win: ^Window) {
	ctx := win.src.gl_context
	if ctx == nil || ctx.kind != .EGL {return}
	surf := wl_win_egl_surface(win)
	egl.MakeCurrent(ctx.egl_display, surf, surf, ctx.egl_context)
}

wl_window_swap_buffers_egl :: proc(win: ^Window) {
	ctx := win.src.gl_context
	if ctx == nil || ctx.kind != .EGL {return}
	if win.src.wl_hidden {return}
	surf := wl_win_egl_surface(win)
	if surf == nil {return}
	wl_ack_pending_configure(win)
	if egl.SwapBuffers(ctx.egl_display, surf) {
		win.src.wl_mapped = true
	}
}

wl_window_swap_interval_egl :: proc(win: ^Window, interval: i32) {
	ctx := win.src.gl_context
	if ctx == nil {return}
	egl.SwapInterval(ctx.egl_display, interval)
}

wl_get_display_egl :: proc() -> rawptr {return rawptr(get_wl_egl_display())}
wl_get_current_context_egl :: proc() -> rawptr {return rawptr(egl.GetCurrentContext())}
wl_get_current_surface_egl :: proc() -> rawptr {
	if get_wl_egl_display() == nil {return nil}
	return rawptr(egl.GetCurrentSurface(0x305A))
}
wl_get_proc_address_egl :: proc(name: cstring) -> rawptr {return egl.GetProcAddress(name)}
wl_extension_supported_egl :: proc(ext: string) -> bool {
	d := get_wl_egl_display()
	if d == nil {return false}
	exts := egl.QueryString(d, egl.EXTENSIONS)
	if exts == nil {return false}
	return strings.contains(string(exts), ext)
}
wl_egl_context_get_source_context :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return rawptr(ctx.egl_context)
}
wl_egl_context_get_surface :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return rawptr(ctx.egl_surface)
}

// OpenGL on Wayland is EGL-backed.
wl_create_context_opengl :: proc(
	hints: ^GL_Hints,
) -> ^GL_Context {return wl_create_context_egl(hints)}
wl_delete_context_opengl :: proc(ctx: ^GL_Context) {wl_delete_context_egl(ctx)}
wl_window_set_context_opengl :: proc(
	win: ^Window,
	ctx: ^GL_Context,
) -> bool {return wl_window_set_context_egl(win, ctx)}
wl_window_get_context_opengl :: proc(win: ^Window) -> ^GL_Context {return win.src.gl_context}
wl_window_make_current_context_opengl :: proc(
	win: ^Window,
) {wl_window_make_current_context_egl(win)}
wl_window_swap_buffers_opengl :: proc(win: ^Window) {wl_window_swap_buffers_egl(win)}
wl_get_current_context_opengl :: proc() -> rawptr {return wl_get_current_context_egl()}
wl_get_current_surface_opengl :: proc() -> rawptr {return wl_get_current_surface_egl()}
wl_window_swap_interval_opengl :: proc(
	win: ^Window,
	interval: i32,
) {wl_window_swap_interval_egl(win, interval)}
wl_get_proc_address_opengl :: proc(name: cstring) -> rawptr {return egl.GetProcAddress(name)}
wl_extension_supported_opengl :: proc(ext: string) -> bool {return wl_extension_supported_egl(
		ext,
	)}

egl_context_wl_egl_window :: proc(ctx: ^GL_Context) -> rawptr {
	if ctx == nil {return nil}
	return ctx.wl_egl_window
}
}
