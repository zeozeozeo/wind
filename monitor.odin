// Monitor enumeration and helpers (platform-independent parts).
package wind

import "core:math"

get_monitors :: proc() -> []^Monitor {
	n := 0
	for node := info.monitors.list.head; node != nil; node = node.next {
		if !node.disconnected { n += 1 }
	}
	if n == 0 { return nil }

	out := make([]^Monitor, n)
	i := 0
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected { continue }
		out[i] = &node.mon
		i += 1
	}
	return out
}

get_monitors_ptr :: proc(max: int, monitors: []^Monitor, count: ^int) -> bool {
	if count != nil { count^ = 0 }
	all := get_monitors()
	defer delete(all)
	if all == nil { return false }
	n := max
	if n < 0 || n > len(all) { n = len(all) }
	if monitors != nil {
		for i in 0 ..< n { monitors[i] = all[i] }
	}
	if count != nil { count^ = n }
	return true
}

get_primary_monitor :: proc() -> ^Monitor {
	if info.monitors.primary != nil { return &info.monitors.primary.mon }
	if info.monitors.list.head != nil { return &info.monitors.list.head.mon }
	return nil
}

monitor_get_name :: proc(monitor: ^Monitor) -> string {
	for b, i in monitor.name {
		if b == 0 { return string(monitor.name[:i]) }
	}
	return string(monitor.name[:])
}

monitor_get_position :: proc(monitor: ^Monitor, x, y: ^i32) -> bool {
	if x != nil { x^ = monitor.x }
	if y != nil { y^ = monitor.y }
	return true
}

monitor_get_scale :: proc(monitor: ^Monitor, x, y: ^f32) -> bool {
	if x != nil { x^ = monitor.scale_x }
	if y != nil { y^ = monitor.scale_y }
	return true
}

monitor_get_physical_size :: proc(monitor: ^Monitor, w, h: ^f32) -> bool {
	if w != nil { w^ = monitor.phys_w }
	if h != nil { h^ = monitor.phys_h }
	return true
}

monitor_set_user_ptr :: proc(monitor: ^Monitor, ptr: rawptr) { monitor.user_ptr = ptr }
monitor_get_user_ptr :: proc(monitor: ^Monitor) -> rawptr { return monitor.user_ptr }

monitor_get_mode :: proc(monitor: ^Monitor, mode: ^Monitor_Mode) -> bool {
	if monitor.mode.w <= 0 || monitor.mode.h <= 0 { return false }
	if mode != nil { mode^ = monitor.mode }
	return true
}

monitor_get_workarea :: proc(monitor: ^Monitor, x, y, width, height: ^i32) -> bool {
	return platform_monitor_get_workarea(monitor, x, y, width, height)
}

monitor_get_modes :: proc(monitor: ^Monitor) -> []Monitor_Mode {
	count: int
	modes := platform_monitor_get_modes(monitor, &count)
	if modes == nil || count <= 0 { return nil }
	return modes[:count]
}

free_modes :: proc(modes: []Monitor_Mode) { delete(modes) }

free_modes_ptr :: proc(modes: [^]Monitor_Mode, count: int) {
	if modes != nil && count > 0 { delete(modes[:count]) }
}

monitor_get_gamma_ramp :: proc(monitor: ^Monitor) -> ^Gamma_Ramp {
	ramp := wind_alloc(Gamma_Ramp)
	if !platform_monitor_get_gamma_ramp(monitor, ramp) { wind_free(ramp); return nil }
	return ramp
}

free_gamma_ramp :: proc(ramp: ^Gamma_Ramp) {
	if ramp == nil { return }
	if ramp.red != nil { delete(ramp.red[:ramp.count]) }
	if ramp.green != nil { delete(ramp.green[:ramp.count]) }
	if ramp.blue != nil { delete(ramp.blue[:ramp.count]) }
	wind_free(ramp)
}

monitor_set_gamma_ramp :: proc(monitor: ^Monitor, ramp: ^Gamma_Ramp) -> bool {
	return platform_monitor_set_gamma_ramp(monitor, ramp)
}

monitor_set_gamma :: proc(monitor: ^Monitor, gamma: f32) -> bool {
	return platform_monitor_set_gamma(monitor, gamma)
}

monitor_request_mode :: proc(monitor: ^Monitor, mode: ^Monitor_Mode, request: Mode_Requests) -> bool {
	return platform_monitor_request_mode(monitor, mode, request)
}

monitor_set_mode :: proc(monitor: ^Monitor, mode: ^Monitor_Mode) -> bool {
	return platform_monitor_set_mode(monitor, mode)
}

monitor_mode_compare :: proc(a, b: ^Monitor_Mode, request: Mode_Requests) -> bool {
	if .All in request {
		return a.w == b.w && a.h == b.h && a.refresh_rate == b.refresh_rate &&
			a.red == b.red && a.green == b.green && a.blue == b.blue
	}
	if .Scale in request && (a.w != b.w || a.h != b.h) { return false }
	if .Refresh in request && a.refresh_rate != b.refresh_rate { return false }
	if .RGB in request && (a.red != b.red || a.green != b.green || a.blue != b.blue) { return false }
	return true
}

monitor_scale_to_window :: proc(monitor: ^Monitor, win: ^Window) -> bool {
	if monitor == nil || win == nil { return false }
	win.w = i32(f32(win.w) * monitor.scale_x)
	win.h = i32(f32(win.h) * monitor.scale_y)
	window_resize(win, win.w, win.h)
	return true
}


monitor_get_modes_ptr :: proc(monitor: ^Monitor, modes: ^[^]Monitor_Mode) -> int {
	list := monitor_get_modes(monitor)
	if modes != nil { modes^ = raw_data(list) } else { delete(list) }
	return len(list)
}

monitor_get_gamma_ramp_ptr :: proc(monitor: ^Monitor, ramp: ^Gamma_Ramp) -> uint {
	tmp := monitor_get_gamma_ramp(monitor)
	if tmp == nil { return 0 }
	defer free_gamma_ramp(tmp)

	if ramp != nil && ramp.red != nil && ramp.green != nil && ramp.blue != nil {
		n := min(ramp.count, tmp.count)
		for i in 0 ..< int(n) {
			ramp.red[i] = tmp.red[i]
			ramp.green[i] = tmp.green[i]
			ramp.blue[i] = tmp.blue[i]
		}
	}
	return tmp.count
}

monitor_set_gamma_ptr :: proc(monitor: ^Monitor, gamma: f32, ptr: [^]u16, count: uint) -> bool {
	if gamma <= 0 || ptr == nil || count == 0 { return false }
	for i in 0 ..< int(count) {
		v := math.pow(f32(i) / f32(count - 1), 1 / gamma) * 65535 + 0.5
		ptr[i] = u16(min(v, 65535))
	}
	ramp := Gamma_Ramp{red = ptr, green = ptr, blue = ptr, count = count}
	return monitor_set_gamma_ramp(monitor, &ramp)
}

monitor_find_closest_mode :: proc(monitor: ^Monitor, mode, closest: ^Monitor_Mode) -> bool {
	count := monitor_get_modes_ptr(monitor, nil)
	if count == 0 { return false }
	modes := make([]Monitor_Mode, count)
	defer delete(modes)
	monitor_get_modes_ptr(monitor, (^[^]Monitor_Mode)(&modes))

	chosen: ^Monitor_Mode
	size_score, rate_score, color_score := max(u32), max(u32), max(u32)

	for i in 0 ..< count {
		m := &modes[i]
		curr_color: u32
		if mode.red != 0 { curr_color += u32(math.abs(i32(m.red) - i32(mode.red))) }
		if mode.blue != 0 { curr_color += u32(math.abs(i32(m.green) - i32(mode.green))) }
		if mode.green != 0 { curr_color += u32(math.abs(i32(m.blue) - i32(mode.blue))) }

		curr_size := u32(math.abs((m.w - mode.w) * (m.w - mode.w) + (m.h - mode.h) * (m.h - mode.h)))
		curr_rate := u32(math.abs(m.refresh_rate - mode.refresh_rate))

		if curr_color < color_score ||
			(curr_color == color_score && curr_size < size_score) ||
			(curr_color == color_score && curr_size == size_score && curr_rate < rate_score) {
			size_score = curr_size
			rate_score = curr_rate
			color_score = curr_color
			chosen = m
		}
	}

	if chosen != nil && closest != nil { closest^ = chosen^ }
	return chosen != nil
}

find_or_create_monitor_node :: proc() -> ^Monitor_Node {
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected { return node }
	}
	node := wind_alloc(Monitor_Node)
	node.next = info.monitors.list.head
	info.monitors.list.head = node
	info.monitors.count += 1
	info.monitors.list.cur = node
	return node
}
