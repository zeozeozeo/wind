#+build openbsd

// OpenBSD gamepads via uhid(4)

package wind

import "core:c"
import "core:os"
import "core:strings"
import "core:sys/posix"
import "core:time"

foreign import obsd_libc "system:c"

foreign obsd_libc {
	ioctl :: proc(fd: c.int, request: c.ulong, arg: rawptr) -> c.int ---
}

// <dev/usb/usb.h>: USB_GET_REPORT_DESC is _IOR('U', 21, struct
// usb_ctl_report_desc); BSD IOC_OUT = 0x40000000, size field at <<16.
@(private = "file")
UHID_REPORT_DESC_REQUEST :: c.ulong(0x4000_0000 | (1028 << 16) | (0x55 << 8) | 21)

@(private = "file")
Uhid_Report_Desc :: struct {
	size: c.int,
	data: [1024]u8,
}

@(private = "file")
Hid_Field :: struct {
	page:        u16,
	usage:       u16,
	report_id:   u8,
	bit_offset:  u16,
	bit_size:    u8,
	logical_min: i32,
	logical_max: i32,
}

@(private = "file")
OpenBSD_Gamepad_Device :: struct {
	fd:         posix.FD,
	path:       string,
	state:      Gamepad_State,
	fields:     [256]Hid_Field,
	field_count: int,
}

@(private = "file")
obsd_gamepads: [dynamic]OpenBSD_Gamepad_Device
@(private = "file")
obsd_gamepad_dir_time: time.Time

@(private = "file")
obsd_ioctl_report_desc :: proc(fd: posix.FD, desc: ^Uhid_Report_Desc) -> bool {
	return ioctl(c.int(fd), UHID_REPORT_DESC_REQUEST, desc) == 0
}

@(private = "file")
obsd_parse_descriptor :: proc(data: []u8, dev: ^OpenBSD_Gamepad_Device) -> bool {
	// Global state
	usage_page: u16
	logical_min: i32
	logical_max: i32
	report_size: u16
	report_count: u16
	report_id: u8

	Global_State :: struct {
		usage_page:  u16,
		logical_min: i32,
		logical_max: i32,
		report_size: u16,
		report_count: u16,
		report_id:   u8,
	}
	global_stack: [8]Global_State
	global_depth: int

	usages: [64]u16
	usage_count: int
	usage_min: u16
	usage_max: u16
	has_usage_range: bool

	bit_offsets: [256]u16

	collection_gamepad: [8]bool
	collection_depth: int
	is_gamepad: bool
	saw_gamepad_app: bool

	sign_extend :: proc(v: u32, size: u32) -> i32 {
		switch size {
		case 1:
			return i32(i8(v))
		case 2:
			return i32(i16(v))
		case 4:
			return i32(i32(v))
		case:
			return i32(v)
		}
	}

	i := 0
	for i < len(data) {
		b := data[i]
		i += 1
		size_code := u32(b & 3)
		item_size := size_code == 3 ? u32(4) : size_code
		typ := (b >> 2) & 3
		tag := (b >> 4) & 15
		if i + int(item_size) > len(data) {return false}
		value: u32
		for j in 0 ..< int(item_size) {
			value |= u32(data[i + int(j)]) << (8 * uint(j))
		}
		i += int(item_size)

		switch typ {
		case 1: // Global
			switch tag {
			case 0: // Usage Page
				usage_page = u16(value)
			case 1: // Logical Minimum
				logical_min = sign_extend(value, item_size)
			case 2: // Logical Maximum
				logical_max = sign_extend(value, item_size)
			case 3: // Physical Minimum
			case 4: // Physical Maximum
			case 7: // Report Size
				report_size = u16(value)
			case 8: // Report ID
				report_id = u8(value)
			case 9: // Report Count
				report_count = u16(value)
			case 10: // Push
				if global_depth < len(global_stack) {
					global_stack[global_depth] = {
						usage_page = usage_page,
						logical_min = logical_min,
						logical_max = logical_max,
						report_size = report_size,
						report_count = report_count,
						report_id = report_id,
					}
					global_depth += 1
				}
			case 11: // Pop
				if global_depth > 0 {
					global_depth -= 1
					g := global_stack[global_depth]
					usage_page = g.usage_page
					logical_min = g.logical_min
					logical_max = g.logical_max
					report_size = g.report_size
					report_count = g.report_count
					report_id = g.report_id
				}
			}
		case 2: // Local
			switch tag {
			case 0: // Usage
				if usage_count < len(usages) {
					usages[usage_count] = u16(value)
					usage_count += 1
				}
			case 1: // Usage Minimum
				usage_min = u16(value)
				has_usage_range = true
			case 2: // Usage Maximum
				usage_max = u16(value)
				has_usage_range = true
			}
		case 0: // Main
			switch tag {
			case 10: // Collection
				app_usage: u16
				if usage_count > 0 {
					app_usage = usages[0]
				} else if has_usage_range {
					app_usage = usage_min
				}
				gamepad_coll := collection_depth == 0 && usage_page == 1 && (app_usage == 4 || app_usage == 5)
				if collection_depth == 0 {
					is_gamepad = gamepad_coll
					if gamepad_coll {saw_gamepad_app = true}
				}
				if collection_depth < len(collection_gamepad) {
					collection_gamepad[collection_depth] = gamepad_coll
					collection_depth += 1
				}
			case 12: // End Collection
				if collection_depth > 0 {
					collection_depth -= 1
					if collection_depth == 0 {is_gamepad = false}
				}
			case 8, 9, 11: // Input, Output, Feature
				if tag == 8 && is_gamepad && report_size > 0 && report_count > 0 {
					for f in 0 ..< int(report_count) {
						usage: u16
						if usage_count > 0 {
							usage = f < usage_count ? usages[f] : 0
						} else if has_usage_range {
							usage = usage_min + u16(f)
						}
						is_data := value & 1 == 0
						is_variable := value & 2 != 0
						if is_data && is_variable && dev.field_count < len(dev.fields) {
							dev.fields[dev.field_count] = {
								page = usage_page,
								usage = usage,
								report_id = report_id,
								bit_offset = bit_offsets[report_id],
								bit_size = u8(report_size),
								logical_min = logical_min,
								logical_max = logical_max,
							}
							dev.field_count += 1
						}
						bit_offsets[report_id] += report_size
					}
				}
			}
			usage_count = 0
			has_usage_range = false
		}
	}
	return saw_gamepad_app && dev.field_count > 0
}

@(private = "file")
obsd_try_open :: proc(path: string) -> bool {
	cpath := strings.clone_to_cstring(path, context.temp_allocator)
	fd := posix.open(cpath, {.NONBLOCK})
	if fd == -1 {return false}

	desc: Uhid_Report_Desc
	if !obsd_ioctl_report_desc(fd, &desc) || desc.size <= 0 || desc.size > len(desc.data) {
		posix.close(fd)
		return false
	}
	dev: OpenBSD_Gamepad_Device
	dev.fd = fd
	if !obsd_parse_descriptor(desc.data[:desc.size], &dev) {
		posix.close(fd)
		return false
	}
	dev.path = strings.clone(path)
	dev.state.connected = true
	append(&obsd_gamepads, dev)
	return true
}

@(private = "file")
obsd_gamepad_scan :: proc() {
	dir_info, serr := os.stat("/dev", context.temp_allocator)
	if serr != nil {return}
	if dir_info.modification_time == obsd_gamepad_dir_time {return}
	obsd_gamepad_dir_time = dir_info.modification_time

	entries, rerr := os.read_directory_by_path("/dev", -1, context.temp_allocator)
	if rerr != nil {return}
	paths: [dynamic]string
	defer delete(paths)
	for e in entries {
		if len(e.name) <= 4 || e.name[:4] != "uhid" {continue}
		only_digits := true
		for c in e.name[4:] {if c < '0' || c > '9' {only_digits = false}}
		if only_digits {append(&paths, e.fullpath)}
	}
	for i in 1 ..< len(paths) {
		for j := i; j > 0 && paths[j] < paths[j - 1]; j -= 1 {
			paths[j], paths[j - 1] = paths[j - 1], paths[j]
		}
	}
	for path in paths {
		known := false
		for d in obsd_gamepads {if d.path == path {known = true; break}}
		if !known {obsd_try_open(path)}
	}
}

@(private = "file")
obsd_extract_field :: proc(buf: []u8, field: ^Hid_Field) -> (raw: i32, ok: bool) {
	bit_pos := int(field.bit_offset)
	if field.report_id != 0 {bit_pos += 8} // report ID byte prefixes the report
	if field.bit_size == 0 || bit_pos < 0 {return 0, false}
	value: u32
	for b in 0 ..< int(field.bit_size) {
		bit := bit_pos + b
		byte_idx := bit / 8
		if byte_idx < 0 || byte_idx >= len(buf) {return 0, false}
		if (buf[byte_idx] >> uint(bit % 8)) & 1 != 0 {
			value |= 1 << uint(b)
		}
	}
	// Sign-extend when the logical range is signed.
	if field.logical_min < 0 && field.bit_size > 0 && field.bit_size < 32 {
		shift := 32 - u32(field.bit_size)
		raw = i32(value << shift) >> shift
	} else {
		raw = i32(value)
	}
	return raw, true
}

@(private = "file")
obsd_apply_report :: proc(dev: ^OpenBSD_Gamepad_Device, buf: []u8) {
	report_id: u8
	has_ids := false
	for i in 0 ..< dev.field_count {
		if dev.fields[i].report_id != 0 {has_ids = true; break}
	}
	if has_ids {
		if len(buf) == 0 {return}
		report_id = buf[0]
	}

	st := Gamepad_State{connected = true}
	seen_lt, seen_rt := false, false
	digital_lt, digital_rt := false, false
	slider_seen := 0

	for i in 0 ..< dev.field_count {
		field := &dev.fields[i]
		if field.report_id != report_id {continue}
		raw, ok := obsd_extract_field(buf, field)
		if !ok {continue}
		norm := f32(0)
		if field.logical_max > field.logical_min {
			norm = (f32(raw) - f32(field.logical_min)) / f32(field.logical_max - field.logical_min)
		}
		switch field.page {
		case 1: // Generic Desktop
			switch field.usage {
			case 0x30:
				st.left_x = clamp(norm * 2 - 1, -1, 1)
			case 0x31:
				st.left_y = clamp(norm * 2 - 1, -1, 1)
			case 0x33:
				st.right_x = clamp(norm * 2 - 1, -1, 1)
			case 0x34:
				st.right_y = clamp(norm * 2 - 1, -1, 1)
			case 0x32:
				st.left_trigger = clamp(norm, 0, 1)
				seen_lt = true
			case 0x35:
				st.right_trigger = clamp(norm, 0, 1)
				seen_rt = true
			case 0x36:
				slider_seen += 1
				if slider_seen == 1 {
					st.left_trigger = clamp(norm, 0, 1)
					seen_lt = true
				} else if slider_seen == 2 {
					st.right_trigger = clamp(norm, 0, 1)
					seen_rt = true
				}
			case 0x39: // Hat switch: 0..7 directions, rest neutral
				st.buttons -= {.DPad_Up, .DPad_Down, .DPad_Left, .DPad_Right}
				switch raw - field.logical_min {
				case 0:
					st.buttons += {.DPad_Up}
				case 1:
					st.buttons += {.DPad_Up, .DPad_Right}
				case 2:
					st.buttons += {.DPad_Right}
				case 3:
					st.buttons += {.DPad_Down, .DPad_Right}
				case 4:
					st.buttons += {.DPad_Down}
				case 5:
					st.buttons += {.DPad_Down, .DPad_Left}
				case 6:
					st.buttons += {.DPad_Left}
				case 7:
					st.buttons += {.DPad_Up, .DPad_Left}
				}
			}
		case 9: // Button
			down := raw != 0
			if !down {continue}
			switch field.usage {
			case 1:
				st.buttons += {.A}
			case 2:
				st.buttons += {.B}
			case 3:
				st.buttons += {.X}
			case 4:
				st.buttons += {.Y}
			case 5:
				st.buttons += {.Left_Shoulder}
			case 6:
				st.buttons += {.Right_Shoulder}
			case 7:
				st.buttons += {.Back}
			case 8:
				st.buttons += {.Start}
			case 9:
				st.buttons += {.Left_Thumb}
			case 10:
				st.buttons += {.Right_Thumb}
			case 11:
				st.buttons += {.Guide}
			case 12:
				digital_lt = true
			case 13:
				digital_rt = true
			}
		}
	}
	if !seen_lt && digital_lt {st.left_trigger = 1}
	if !seen_rt && digital_rt {st.right_trigger = 1}
	dev.state = st
}

@(private = "file")
obsd_gamepad_update :: proc(dev: ^OpenBSD_Gamepad_Device) -> bool {
	buf: [1024]u8 // max uhid report size (usb_ctl_report)
	for {
		n := posix.read(dev.fd, &buf[0], size_of(buf))
		if n < 0 {
			if posix.errno() == .EAGAIN {return true}
			return false
		}
		if n == 0 {return false}
		obsd_apply_report(dev, buf[:int(n)])
		if int(n) < size_of(buf) {return true}
	}
}

@(private = "file")
obsd_gamepad_refresh :: proc() {
	obsd_gamepad_scan()
	for i := len(obsd_gamepads) - 1; i >= 0; i -= 1 {
		if !obsd_gamepad_update(&obsd_gamepads[i]) {
			posix.close(obsd_gamepads[i].fd)
			delete(obsd_gamepads[i].path)
			ordered_remove(&obsd_gamepads, i)
		}
	}
}

openbsd_shutdown_gamepads :: proc() {
	for i in 0 ..< len(obsd_gamepads) {
		if obsd_gamepads[i].fd != -1 {posix.close(obsd_gamepads[i].fd)}
		delete(obsd_gamepads[i].path)
	}
	if obsd_gamepads != nil {delete(obsd_gamepads); obsd_gamepads = nil}
	obsd_gamepad_dir_time = {}
}

platform_gamepad_count :: proc() -> int {
	obsd_gamepad_refresh()
	return len(obsd_gamepads)
}

platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	obsd_gamepad_refresh()
	if index < 0 || index >= len(obsd_gamepads) {return {}, false}
	return obsd_gamepads[index].state, true
}

// No force-feedback API?

platform_gamepad_supports_vibration :: proc(index: int) -> bool {
	_ = index
	return false
}

platform_gamepad_set_vibration :: proc(index: int, low, high: f32, duration_ms: u32) -> bool {
	_ = index
	_ = low
	_ = high
	_ = duration_ms
	return false
}

platform_gamepad_stop_vibration :: proc(index: int) -> bool {
	_ = index
	return false
}

platform_vibrate :: proc(duration_ms: u32, strength: f32) -> bool {
	_ = duration_ms
	_ = strength
	return false
}

platform_stop_vibration :: proc() -> bool {
	return false
}
