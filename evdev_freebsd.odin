#+build freebsd

package wind

import "core:c"
import "core:os"
import "core:strings"
import sysfreebsd "core:sys/freebsd"
import "core:sys/posix"
import "core:time"

// Gamepads (evdev)

@(private = "file")
EV_KEY_LINUX :: 0x01
@(private = "file")
EV_ABS_LINUX :: 0x03
@(private = "file")
ABS_X_LINUX :: 0x00
@(private = "file")
ABS_Y_LINUX :: 0x01
@(private = "file")
ABS_Z_LINUX :: 0x02
@(private = "file")
ABS_RX_LINUX :: 0x03
@(private = "file")
ABS_RY_LINUX :: 0x04
@(private = "file")
ABS_RZ_LINUX :: 0x05
@(private = "file")
ABS_HAT0X_LINUX :: 0x10
@(private = "file")
ABS_HAT0Y_LINUX :: 0x11
@(private = "file")
BTN_SOUTH_LINUX :: 0x130
@(private = "file")
BTN_EAST_LINUX :: 0x131
@(private = "file")
BTN_NORTH_LINUX :: 0x133
@(private = "file")
BTN_WEST_LINUX :: 0x134
@(private = "file")
BTN_TL_LINUX :: 0x136
@(private = "file")
BTN_TR_LINUX :: 0x137
@(private = "file")
BTN_TL2_LINUX :: 0x138
@(private = "file")
BTN_TR2_LINUX :: 0x139
@(private = "file")
BTN_SELECT_LINUX :: 0x13a
@(private = "file")
BTN_START_LINUX :: 0x13b
@(private = "file")
BTN_MODE_LINUX :: 0x13c
@(private = "file")
BTN_THUMBL_LINUX :: 0x13d
@(private = "file")
BTN_THUMBR_LINUX :: 0x13e

@(private = "file")
Linux_Input_Absinfo :: struct {
	value, minimum, maximum, fuzz, flat, resolution: i32,
}

when ODIN_ARCH == .amd64 || ODIN_ARCH == .arm64 || ODIN_ARCH == .riscv64 {
@(private = "file")
Linux_Input_Event :: struct {
	sec, usec: i64,
	typ, code: u16,
	value:     i32,
}
} else {
@(private = "file")
Linux_Input_Event :: struct {
	sec, usec: i32,
	typ, code: u16,
	value:     i32,
}
}

@(private = "file")
Linux_Gamepad_Device :: struct {
	fd:            posix.FD,
	path:          string,
	state:         Gamepad_State,
	abs_min:       [64]i32,
	abs_max:       [64]i32,
	has_abs:       [64]bool,
	has_trig_axes: bool,
}

@(private = "file")
linux_gamepads: [dynamic]Linux_Gamepad_Device
@(private = "file")
linux_gamepad_dir_time: time.Time

@(private = "file")
linux_ev_ioc :: proc(nr: u32, len: u32) -> u32 {
	return (2 << 30) | (0x45 << 8) | nr | (len << 16)
}

@(private = "file")
linux_gamepad_ioctl :: proc(fd: posix.FD, request: u32, arg: rawptr) -> bool {
	_, err := sysfreebsd.ioctl(sysfreebsd.Fd(i32(fd)), c.ulong(request), uintptr(arg))
	return err == nil
}

@(private = "file")
linux_gamepad_bit :: proc(bits: []u8, code: int) -> bool {
	return (bits[code / 8] >> uint(code % 8)) & 1 != 0
}

@(private = "file")
linux_gamepad_try_open :: proc(path: string) -> bool {
	// os paths are not NUL-terminated; open() needs a cstring copy.
	cpath := strings.clone_to_cstring(path, context.temp_allocator)
	fd := posix.open(cpath, {.NONBLOCK})
	if fd == -1 {return false}

	key_bits: [96]u8
	if !linux_gamepad_ioctl(
		   fd,
		   linux_ev_ioc(0x20 + EV_KEY_LINUX, u32(size_of(key_bits))),
		   &key_bits[0],
	   ) ||
	   !linux_gamepad_bit(key_bits[:], BTN_SOUTH_LINUX) {
		posix.close(fd)
		return false
	}
	abs_bits: [8]u8
	if !linux_gamepad_ioctl(
		   fd,
		   linux_ev_ioc(0x20 + EV_ABS_LINUX, u32(size_of(abs_bits))),
		   &abs_bits[0],
	   ) ||
	   !linux_gamepad_bit(abs_bits[:], ABS_X_LINUX) ||
	   !linux_gamepad_bit(abs_bits[:], ABS_Y_LINUX) {
		posix.close(fd)
		return false
	}

	dev: Linux_Gamepad_Device
	dev.fd = fd
	dev.path = strings.clone(path)
	dev.state.connected = true
	set_axis :: proc(dev: ^Linux_Gamepad_Device, axis: int, v: i32) {
		lo := f32(dev.abs_min[axis])
		hi := f32(dev.abs_max[axis])
		if hi <= lo {return}
		norm := (f32(v) - lo) / (hi - lo)
		switch axis {
		case ABS_X_LINUX:
			dev.state.left_x = clamp(norm * 2 - 1, -1, 1)
		case ABS_Y_LINUX:
			dev.state.left_y = clamp(norm * 2 - 1, -1, 1)
		case ABS_RX_LINUX:
			dev.state.right_x = clamp(norm * 2 - 1, -1, 1)
		case ABS_RY_LINUX:
			dev.state.right_y = clamp(norm * 2 - 1, -1, 1)
		case ABS_Z_LINUX:
			dev.state.left_trigger = clamp(norm, 0, 1)
		case ABS_RZ_LINUX:
			dev.state.right_trigger = clamp(norm, 0, 1)
		case ABS_HAT0X_LINUX:
			dev.state.buttons -= {.DPad_Left, .DPad_Right}
			if v < 0 {dev.state.buttons += {.DPad_Left}}
			if v > 0 {dev.state.buttons += {.DPad_Right}}
		case ABS_HAT0Y_LINUX:
			dev.state.buttons -= {.DPad_Up, .DPad_Down}
			if v < 0 {dev.state.buttons += {.DPad_Up}}
			if v > 0 {dev.state.buttons += {.DPad_Down}}
		}
	}
	for axis in 0 ..< 64 {
		if !linux_gamepad_bit(abs_bits[:], axis) {continue}
		info: Linux_Input_Absinfo
		req := linux_ev_ioc(0x40 + u32(axis), u32(size_of(info)))
		if !linux_gamepad_ioctl(fd, req, &info) {continue}
		dev.abs_min[axis] = info.minimum
		dev.abs_max[axis] = info.maximum
		dev.has_abs[axis] = true
		if axis == ABS_Z_LINUX || axis == ABS_RZ_LINUX {dev.has_trig_axes = true}
		set_axis(&dev, axis, info.value)
	}
	append(&linux_gamepads, dev)
	return true
}

@(private = "file")
linux_gamepad_scan :: proc() {
	dir_info, serr := os.stat("/dev/input", context.temp_allocator)
	if serr != nil {return}
	if dir_info.modification_time == linux_gamepad_dir_time {return}
	linux_gamepad_dir_time = dir_info.modification_time

	entries, rerr := os.read_directory_by_path("/dev/input", -1, context.temp_allocator)
	if rerr != nil {return}
	paths: [dynamic]string
	defer delete(paths)
	for e in entries {
		if len(e.name) <= 5 || e.name[:5] != "event" {continue}
		only_digits := true
		for c in e.name[5:] {if c < '0' || c > '9' {only_digits = false}}
		if only_digits {append(&paths, e.fullpath)}
	}
	for i in 1 ..< len(paths) {
		for j := i; j > 0 && paths[j] < paths[j - 1]; j -= 1 {
			paths[j], paths[j - 1] = paths[j - 1], paths[j]
		}
	}
	for path in paths {
		known := false
		for d in linux_gamepads {if d.path == path {known = true; break}}
		if !known {linux_gamepad_try_open(path)}
	}
}

@(private = "file")
linux_gamepad_update :: proc(dev: ^Linux_Gamepad_Device) -> bool {
	buf: [64]Linux_Input_Event
	for {
		n := posix.read(dev.fd, ([^]u8)(&buf[0]), size_of(buf))
		if n < 0 {
			if posix.errno() == .EAGAIN {return true}
			return false
		}
		if n == 0 {return false}
		count := int(n) / size_of(Linux_Input_Event)
		for ei in 0 ..< count {
			ev := &buf[ei]
			set_btn :: proc(state: ^Gamepad_State, button: Gamepad_Button, down: bool) {
				if down {state.buttons += {button}} else {state.buttons -= {button}}
			}
			switch ev.typ {
			case EV_KEY_LINUX:
				down := ev.value != 0
				switch ev.code {
				case BTN_SOUTH_LINUX:
					set_btn(&dev.state, .A, down)
				case BTN_EAST_LINUX:
					set_btn(&dev.state, .B, down)
				case BTN_WEST_LINUX:
					set_btn(&dev.state, .X, down)
				case BTN_NORTH_LINUX:
					set_btn(&dev.state, .Y, down)
				case BTN_TL_LINUX:
					set_btn(&dev.state, .Left_Shoulder, down)
				case BTN_TR_LINUX:
					set_btn(&dev.state, .Right_Shoulder, down)
				case BTN_TL2_LINUX:
					if !dev.has_trig_axes {dev.state.left_trigger = down ? 1 : 0}
				case BTN_TR2_LINUX:
					if !dev.has_trig_axes {dev.state.right_trigger = down ? 1 : 0}
				case BTN_SELECT_LINUX:
					set_btn(&dev.state, .Back, down)
				case BTN_START_LINUX:
					set_btn(&dev.state, .Start, down)
				case BTN_MODE_LINUX:
					set_btn(&dev.state, .Guide, down)
				case BTN_THUMBL_LINUX:
					set_btn(&dev.state, .Left_Thumb, down)
				case BTN_THUMBR_LINUX:
					set_btn(&dev.state, .Right_Thumb, down)
				}
			case EV_ABS_LINUX:
				axis := int(ev.code)
				if axis >= 0 && axis < 64 && dev.has_abs[axis] {
					lo := f32(dev.abs_min[axis])
					hi := f32(dev.abs_max[axis])
					if hi > lo {
						norm := (f32(ev.value) - lo) / (hi - lo)
						switch axis {
						case ABS_X_LINUX:
							dev.state.left_x = clamp(norm * 2 - 1, -1, 1)
						case ABS_Y_LINUX:
							dev.state.left_y = clamp(norm * 2 - 1, -1, 1)
						case ABS_RX_LINUX:
							dev.state.right_x = clamp(norm * 2 - 1, -1, 1)
						case ABS_RY_LINUX:
							dev.state.right_y = clamp(norm * 2 - 1, -1, 1)
						case ABS_Z_LINUX:
							dev.state.left_trigger = clamp(norm, 0, 1)
						case ABS_RZ_LINUX:
							dev.state.right_trigger = clamp(norm, 0, 1)
						case ABS_HAT0X_LINUX:
							dev.state.buttons -= {.DPad_Left, .DPad_Right}
							if ev.value < 0 {dev.state.buttons += {.DPad_Left}}
							if ev.value > 0 {dev.state.buttons += {.DPad_Right}}
						case ABS_HAT0Y_LINUX:
							dev.state.buttons -= {.DPad_Up, .DPad_Down}
							if ev.value < 0 {dev.state.buttons += {.DPad_Up}}
							if ev.value > 0 {dev.state.buttons += {.DPad_Down}}
						}
					}
				}
			}
		}
		if n < size_of(buf) {return true}
	}
}

@(private = "file")
linux_gamepad_refresh :: proc() {
	linux_gamepad_scan()
	for i := len(linux_gamepads) - 1; i >= 0; i -= 1 {
		if !linux_gamepad_update(&linux_gamepads[i]) {
			posix.close(linux_gamepads[i].fd)
			delete(linux_gamepads[i].path)
			ordered_remove(&linux_gamepads, i)
		}
	}
}

platform_gamepad_count :: proc() -> int {
	linux_gamepad_refresh()
	return len(linux_gamepads)
}

platform_gamepad_state :: proc(index: int) -> (state: Gamepad_State, ok: bool) {
	linux_gamepad_refresh()
	if index < 0 || index >= len(linux_gamepads) {return {}, false}
	return linux_gamepads[index].state, true
}

freebsd_shutdown_pollers :: proc() {
	for i in 0 ..< len(linux_gamepads) {
		if linux_gamepads[i].fd != -1 {posix.close(linux_gamepads[i].fd)}
		delete(linux_gamepads[i].path)
	}
	if linux_gamepads != nil {delete(linux_gamepads); linux_gamepads = nil}
	linux_gamepad_dir_time = {}
}
