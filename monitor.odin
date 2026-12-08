// Monitor enumeration and helpers (platform-independent parts).
package wind

import "core:math"

@(require_results)
monitors :: proc() -> []^Monitor {
	n := 0
	for node := info.monitors.list.head; node != nil; node = node.next {
		if !node.disconnected {n += 1}
	}
	if n == 0 {return nil}

	out := make([]^Monitor, n)
	i := 0
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected {continue}
		out[i] = &node.mon
		i += 1
	}
	return out
}

@(require_results)
primary_monitor :: proc() -> ^Monitor {
	if info.monitors.primary != nil {return &info.monitors.primary.mon}
	if info.monitors.list.head != nil {return &info.monitors.list.head.mon}
	return nil
}

@(require_results)
monitor_name :: proc(monitor: ^Monitor) -> string {
	for b, i in monitor.name {
		if b == 0 {return string(monitor.name[:i])}
	}
	return string(monitor.name[:])
}

@(require_results)
monitor_position :: proc(monitor: ^Monitor) -> (x, y: i32) {
	return monitor.x, monitor.y
}

@(require_results)
monitor_scale :: proc(monitor: ^Monitor) -> (x, y: f32) {
	return monitor.scale_x, monitor.scale_y
}

@(require_results)
monitor_physical_size :: proc(monitor: ^Monitor) -> (w, h: f32) {
	return monitor.phys_w, monitor.phys_h
}

@(require_results)
monitor_user_data :: proc(monitor: ^Monitor) -> rawptr {return monitor.user_ptr}
monitor_set_user_data :: proc(monitor: ^Monitor, ptr: rawptr) {monitor.user_ptr = ptr}

@(require_results)
monitor_mode :: proc(monitor: ^Monitor) -> (mode: Monitor_Mode, ok: bool) {
	if monitor.mode.w <= 0 || monitor.mode.h <= 0 {return {}, false}
	return monitor.mode, true
}

@(require_results)
monitor_workarea :: proc(monitor: ^Monitor) -> (rect: Rect, ok: bool) {
	ok = platform_monitor_workarea(monitor, &rect.x, &rect.y, &rect.w, &rect.h)
	return
}

@(require_results)
monitor_modes :: proc(monitor: ^Monitor) -> []Monitor_Mode {
	count: int
	modes := platform_monitor_get_modes(monitor, &count)
	if modes == nil || count <= 0 {return nil}
	return modes[:count]
}

@(require_results)
monitor_gamma_ramp :: proc(monitor: ^Monitor) -> (ramp: Gamma_Ramp, ok: bool) {
	if !platform_monitor_get_gamma_ramp(monitor, &ramp) {
		monitor_gamma_ramp_destroy(ramp)
		return {}, false
	}
	return ramp, true
}

monitor_gamma_ramp_destroy :: proc(ramp: Gamma_Ramp) {
	delete(ramp.red)
	delete(ramp.green)
	delete(ramp.blue)
}

monitor_set_gamma_ramp :: proc(monitor: ^Monitor, ramp: Gamma_Ramp) -> bool {
	r := ramp
	return platform_monitor_set_gamma_ramp(monitor, &r)
}

monitor_set_gamma :: proc(monitor: ^Monitor, gamma: f32) -> bool {
	return platform_monitor_set_gamma(monitor, gamma)
}

monitor_request_mode :: proc(
	monitor: ^Monitor,
	mode: Monitor_Mode,
	request: Mode_Requests,
) -> bool {
	m := mode
	return platform_monitor_request_mode(monitor, &m, request)
}

monitor_set_mode :: proc(monitor: ^Monitor, mode: Monitor_Mode) -> bool {
	m := mode
	return platform_monitor_set_mode(monitor, &m)
}

@(require_results)
monitor_mode_matches :: proc(a, b: Monitor_Mode, request: Mode_Requests) -> bool {
	if .All in request {
		return(
			a.w == b.w &&
			a.h == b.h &&
			a.refresh_rate == b.refresh_rate &&
			a.red == b.red &&
			a.green == b.green &&
			a.blue == b.blue \
		)
	}
	if .Scale in request && (a.w != b.w || a.h != b.h) {return false}
	if .Refresh in request && a.refresh_rate != b.refresh_rate {return false}
	if .RGB in request && (a.red != b.red || a.green != b.green || a.blue != b.blue) {return false}
	return true
}

@(require_results)
monitor_find_closest_mode :: proc(
	monitor: ^Monitor,
	mode: Monitor_Mode,
) -> (
	closest: Monitor_Mode,
	ok: bool,
) {
	modes := monitor_modes(monitor)
	defer delete(modes)
	if len(modes) == 0 {return {}, false}

	size_score, rate_score, color_score := max(u32), max(u32), max(u32)

	for m in modes {
		curr_color: u32
		if mode.red != 0 {curr_color += u32(math.abs(i32(m.red) - i32(mode.red)))}
		if mode.blue != 0 {curr_color += u32(math.abs(i32(m.green) - i32(mode.green)))}
		if mode.green != 0 {curr_color += u32(math.abs(i32(m.blue) - i32(mode.blue)))}

		curr_size := u32(
			math.abs((m.w - mode.w) * (m.w - mode.w) + (m.h - mode.h) * (m.h - mode.h)),
		)
		curr_rate := u32(math.abs(m.refresh_rate - mode.refresh_rate))

		if curr_color < color_score ||
		   (curr_color == color_score && curr_size < size_score) ||
		   (curr_color == color_score && curr_size == size_score && curr_rate < rate_score) {
			size_score = curr_size
			rate_score = curr_rate
			color_score = curr_color
			closest = m
			ok = true
		}
	}
	return
}

find_or_create_monitor_node :: proc() -> ^Monitor_Node {
	for node := info.monitors.list.head; node != nil; node = node.next {
		if node.disconnected {return node}
	}
	node := new(Monitor_Node)
	node.next = info.monitors.list.head
	info.monitors.list.head = node
	info.monitors.count += 1
	info.monitors.list.cur = node
	return node
}
