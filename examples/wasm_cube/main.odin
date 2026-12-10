package main

import wind "../.."
import "core:fmt"
import "core:math"
import "core:strings"
import "core:time"

glClearColor:           proc "c" (r, g, b, a: f32)
glClear:                proc "c" (mask: u32)
glViewport:             proc "c" (x, y, w, h: i32)
glEnable:               proc "c" (cap: u32)
glDepthFunc:            proc "c" (func: u32)
glGenBuffers:           proc "c" (n: i32, buffers: ^u32)
glBindBuffer:           proc "c" (target: u32, buffer: u32)
glBufferData:           proc "c" (target: u32, size: int, data: rawptr, usage: u32)
glDeleteBuffers:        proc "c" (n: i32, buffers: ^u32)
glGenTextures:          proc "c" (n: i32, textures: ^u32)
glBindTexture:          proc "c" (target: u32, texture: u32)
glDeleteTextures:       proc "c" (n: i32, textures: ^u32)
glTexImage2D:           proc "c" (target: u32, level: i32, internal_format: i32, w, h: i32, border: i32, format: u32, type: u32, pixels: rawptr)
glTexParameteri:        proc "c" (target: u32, pname: u32, param: i32)
glGenerateMipmap:         proc "c" (target: u32)
glActiveTexture:        proc "c" (texture: u32)
glCreateShader:         proc "c" (type: u32) -> u32
glShaderSource:         proc "c" (shader: u32, count: i32, sources: ^cstring, lengths: ^i32)
glCompileShader:        proc "c" (shader: u32)
glGetShaderiv:          proc "c" (shader: u32, pname: u32, params: ^i32)
glGetShaderInfoLog:     proc "c" (shader: u32, bufsize: i32, length: ^i32, infolog: ^u8)
glDeleteShader:         proc "c" (shader: u32)
glCreateProgram:        proc "c" () -> u32
glAttachShader:         proc "c" (program, shader: u32)
glLinkProgram:          proc "c" (program: u32)
glGetProgramiv:         proc "c" (program: u32, pname: u32, params: ^i32)
glDeleteProgram:        proc "c" (program: u32)
glUseProgram:           proc "c" (program: u32)
glGetUniformLocation:   proc "c" (program: u32, name: cstring) -> i32
glGetAttribLocation:    proc "c" (program: u32, name: cstring) -> i32
glUniformMatrix4fv:     proc "c" (location: i32, count: i32, transpose: bool, value: ^f32)
glUniform1i:            proc "c" (location: i32, value: i32)
glUniform3f:            proc "c" (location: i32, x, y, z: f32)
glEnableVertexAttribArray: proc "c" (index: u32)
glDisableVertexAttribArray: proc "c" (index: u32)
glVertexAttribPointer:  proc "c" (index: u32, size: i32, type: u32, normalized: bool, stride: i32, pointer: rawptr)
glDrawElements:         proc "c" (mode: u32, count: i32, type: u32, indices: rawptr)

load :: proc(name: string, dst: ^$T) {
	dst^ = (T)(wind.get_proc_address_opengl(name))
}

GL_COLOR_BUFFER_BIT :: u32(0x00004000)
GL_DEPTH_BUFFER_BIT :: u32(0x00000100)
GL_TRIANGLES        :: u32(0x0004)
GL_ARRAY_BUFFER     :: u32(0x8892)
GL_ELEMENT_ARRAY_BUFFER :: u32(0x8893)
GL_STATIC_DRAW      :: u32(0x88E4)
GL_FLOAT            :: u32(0x1406)
GL_UNSIGNED_SHORT   :: u32(0x1403)
GL_UNSIGNED_BYTE    :: u32(0x1401)
GL_TEXTURE_2D       :: u32(0x0DE1)
GL_TEXTURE0         :: u32(0x84C0)
GL_RGBA             :: u32(0x1908)
GL_DEPTH_TEST       :: u32(0x0B71)
GL_LEQUAL           :: u32(0x0203)
GL_TEXTURE_MIN_FILTER :: u32(0x2801)
GL_TEXTURE_MAG_FILTER :: u32(0x2800)
GL_TEXTURE_WRAP_S   :: u32(0x2802)
GL_TEXTURE_WRAP_T   :: u32(0x2803)
GL_LINEAR           :: i32(0x2601)
GL_LINEAR_MIPMAP_LINEAR :: i32(0x2703)
GL_CLAMP_TO_EDGE    :: i32(0x812F)
GL_VERTEX_SHADER    :: u32(0x8B31)
GL_FRAGMENT_SHADER  :: u32(0x8B30)
GL_COMPILE_STATUS   :: u32(0x8B81)
GL_LINK_STATUS      :: u32(0x8B82)

Mat4 :: [16]f32

mat_identity :: proc() -> Mat4 {
	return {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1}
}

mat_mul :: proc(a, b: Mat4) -> Mat4 {
	out: Mat4
	for col in 0 ..< 4 {
		for row in 0 ..< 4 {
			s: f32
			for k in 0 ..< 4 {
				s += a[k * 4 + row] * b[col * 4 + k]
			}
			out[col * 4 + row] = s
		}
	}
	return out
}

mat_perspective :: proc(fovy_rad, aspect, near, far: f32) -> Mat4 {
	f := f32(1) / math.tan(fovy_rad / 2)
	out: Mat4
	out[0] = f / aspect
	out[5] = f
	out[10] = (far + near) / (near - far)
	out[11] = -1
	out[14] = 2 * far * near / (near - far)
	return out
}

mat_rot_x :: proc(a: f32) -> Mat4 {
	c, s := math.cos(a), math.sin(a)
	return {1, 0, 0, 0, 0, c, s, 0, 0, -s, c, 0, 0, 0, 0, 1}
}

mat_rot_y :: proc(a: f32) -> Mat4 {
	c, s := math.cos(a), math.sin(a)
	return {c, 0, -s, 0, 0, 1, 0, 0, s, 0, c, 0, 0, 0, 0, 1}
}

mat_translate :: proc(x, y, z: f32) -> Mat4 {
	m := mat_identity()
	m[12], m[13], m[14] = x, y, z
	return m
}

TEX_SIZE :: 512

hash2 :: proc(x, y, seed: i32) -> u32 {
	h := u32(x * 374761393 + y * 668265263 + seed * 974634211)
	h = (h ~ (h >> 13)) * 1274126177
	return (h ~ (h >> 16)) & 0xFFFF
}

vnoise :: proc(x, y: f32, seed: i32) -> f32 {
	xi, yi := i32(math.floor(x)), i32(math.floor(y))
	xf, yf := x - f32(xi), y - f32(yi)
	sx := xf * xf * (3 - 2 * xf)
	sy := yf * yf * (3 - 2 * yf)
	a := f32(hash2(xi, yi, seed)) / 65535.0
	b := f32(hash2(xi + 1, yi, seed)) / 65535.0
	c := f32(hash2(xi, yi + 1, seed)) / 65535.0
	d := f32(hash2(xi + 1, yi + 1, seed)) / 65535.0
	return a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy
}

fbm :: proc(x, y: f32, seed: i32, octaves := 4) -> f32 {
	sum, amp, freq, norm := f32(0), f32(1), f32(1), f32(0)
	for o in 0 ..< octaves {
		sum += vnoise(x * freq, y * freq, seed + i32(o) * 17) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.1
	}
	return sum / norm
}

Texture_Kind :: enum u8 { Brick, Marble, Wood, Checker, Grass, Metal }

make_texture_pixels :: proc(kind: Texture_Kind) -> []u8 {
	px := make([]u8, TEX_SIZE * TEX_SIZE * 4)
	setp :: proc(px: []u8, x, y: int, r, g, b: f32) {
		i := (y * TEX_SIZE + x) * 4
		to_u8 :: proc(v: f32) -> u8 { return u8(clamp(v, 0, 255) + 0.5) }
		px[i] = to_u8(r)
		px[i + 1] = to_u8(g)
		px[i + 2] = to_u8(b)
		px[i + 3] = 255
	}
	for iy in 0 ..< TEX_SIZE {
		for ix in 0 ..< TEX_SIZE {
			x := ix * 256 / TEX_SIZE
			y := iy * 256 / TEX_SIZE
			#partial switch kind {
			case .Brick:
				row_h := 32
				brick_w := 64
				row := y / row_h
				off := (row % 2) * (brick_w / 2)
				bx := (x + off) / brick_w
				ex := (x + off) % brick_w
				ey := y % row_h
				n := f32(hash2(i32(x), i32(y), 7)) / 65535.0
				if ex < 5 || ey < 5 {
					g := 150 + n * 30
					setp(px, ix, iy, g, g * 0.96, g * 0.90)
				} else {
					hv := hash2(i32(bx), i32(row), 31)
					br := 165 + f32(hv % 40) + (n - 0.5) * 36
					bg := 78 + f32((hv >> 4) % 26) + (n - 0.5) * 22
					bb := 60 + f32((hv >> 9) % 20) + (n - 0.5) * 18
					edge := f32(min(ex, ey)) / 5
					shade := 0.82 + 0.18 * clamp(edge, 0, 1)
					setp(px, ix, iy, br * shade, bg * shade, bb * shade)
				}
			case .Marble:
				n := fbm(f32(x) * 0.015, f32(y) * 0.015, 11, 5)
				vein := math.sin(f32(x) * 0.045 + n * 9.0)
				base := 238 - n * 38
				vr := base - 130 * math.exp(-vein * vein * 90)
				setp(px, ix, iy, vr, vr * 0.99, vr * 1.02 + 3)
			case .Wood:
				plank_h := 36
				row := y / plank_h
				ey := y % plank_h
				hv := hash2(i32(row), 3, 47)
				grain := math.sin(f32(y) * 0.85 + fbm(f32(x) * 0.02, f32(y) * 0.08, 5, 3) * 7.0)
				n := f32(hash2(i32(x), i32(y), 13)) / 65535.0
				br := 150 + f32(hv % 36) + grain * 16 + (n - 0.5) * 18
				bg := 104 + f32((hv >> 5) % 26) + grain * 11 + (n - 0.5) * 14
				bb := 62 + f32((hv >> 8) % 16) + grain * 6
				if ey < 3 {
					br, bg, bb = 74, 52, 30
				} else if ey == 3 {
					br, bg, bb = 108, 76, 44
				}
				setp(px, ix, iy, br, bg, bb)
			case .Checker:
				cell := 32
				dark := ((x / cell) + (y / cell)) % 2 == 1
				n := (f32(hash2(i32(x), i32(y), 23)) / 65535.0 - 0.5) * 22
				base: f32 = dark ? 38 : 228
				e := min(min(x % cell, cell - 1 - x % cell), min(y % cell, cell - 1 - y % cell))
				shade: f32 = e < 2 ? 0.82 : 1.0
				v := (base + n) * shade
				setp(px, ix, iy, v, v, v + 4)
			case .Grass:
				t := fbm(f32(x) * 0.03, f32(y) * 0.03, 19, 4)
				n := f32(hash2(i32(x), i32(y), 29)) / 65535.0
				r := 66 + t * 52 + (n - 0.5) * 26
				g := 138 + t * 44 + (n - 0.5) * 30
				b := 58 + t * 30
				hv := hash2(i32(x), i32(y), 41)
				if hv % 17 == 0 {
					r, g, b = 150, 205, 105
				} else if hv % 23 == 0 {
					r, g, b = 44, 92, 40
				}
				setp(px, ix, iy, r, g, b)
			case .Metal:
				panel := 128
				lx, ly := x % panel, y % panel
				grad := 150 + f32(lx + ly) * 28 / 255
				brush := (f32(hash2(i32(x / 8), i32(y), 53)) / 65535.0 - 0.5) * 14
				v := grad + brush
				r, g, b := v, v * 1.01, v * 1.06
				edge := min(min(lx, panel - 1 - lx), min(ly, panel - 1 - ly))
				if edge < 4 {
					r, g, b = 92, 95, 101
				}
				for cx in ([?]int{14, panel - 14}) {
					for cy in ([?]int{14, panel - 14}) {
						dx, dy := f32(lx - cx), f32(ly - cy)
						d2 := dx * dx + dy * dy
						if d2 < 49 {
							sh := d2 < 16 ? 150 : 96
							r, g, b = f32(sh), f32(sh), f32(sh + 6)
						}
					}
				}
				setp(px, ix, iy, r, g, b)
			}
		}
	}
	return px
}

FACE_KINDS := [6]Texture_Kind{.Brick, .Marble, .Wood, .Checker, .Grass, .Metal}

build_cube :: proc(verts: []f32, indices: []u16) {
	faces := [6]struct {
		normal:  [3]f32,
		corners: [4][3]f32,
	}{
		{{0, 0, 1}, {{-0.5, -0.5, 0.5}, {0.5, -0.5, 0.5}, {0.5, 0.5, 0.5}, {-0.5, 0.5, 0.5}}},
		{{0, 0, -1}, {{0.5, -0.5, -0.5}, {-0.5, -0.5, -0.5}, {-0.5, 0.5, -0.5}, {0.5, 0.5, -0.5}}},
		{{1, 0, 0}, {{0.5, -0.5, 0.5}, {0.5, -0.5, -0.5}, {0.5, 0.5, -0.5}, {0.5, 0.5, 0.5}}},
		{{-1, 0, 0}, {{-0.5, -0.5, -0.5}, {-0.5, -0.5, 0.5}, {-0.5, 0.5, 0.5}, {-0.5, 0.5, -0.5}}},
		{{0, 1, 0}, {{-0.5, 0.5, 0.5}, {0.5, 0.5, 0.5}, {0.5, 0.5, -0.5}, {-0.5, 0.5, -0.5}}},
		{{0, -1, 0}, {{-0.5, -0.5, -0.5}, {0.5, -0.5, -0.5}, {0.5, -0.5, 0.5}, {-0.5, -0.5, 0.5}}},
	}
	uvs := [4][2]f32{{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	for f in 0 ..< 6 {
		base := f * 4
		for c in 0 ..< 4 {
			o := (base + c) * 8
			verts[o] = faces[f].corners[c][0]
			verts[o + 1] = faces[f].corners[c][1]
			verts[o + 2] = faces[f].corners[c][2]
			verts[o + 3] = faces[f].normal[0]
			verts[o + 4] = faces[f].normal[1]
			verts[o + 5] = faces[f].normal[2]
			verts[o + 6] = uvs[c][0]
			verts[o + 7] = uvs[c][1]
		}
		io := f * 6
		b := u16(base)
		indices[io] = b
		indices[io + 1] = b + 1
		indices[io + 2] = b + 2
		indices[io + 3] = b
		indices[io + 4] = b + 2
		indices[io + 5] = b + 3
	}
}

win: ^wind.Window
program: u32
vbo, ibo: u32
textures: [6]u32
loc_mvp, loc_model, loc_tex, loc_light: i32
att_pos, att_normal, att_uv: i32

yaw: f32 = 0.6
pitch: f32 = 0.35
dist: f32 = 3.2
dragging: bool
last_mx, last_my: i32

shader_src_vert :: `
attribute vec3 a_pos;
attribute vec3 a_normal;
attribute vec2 a_uv;
uniform mat4 u_mvp;
uniform mat4 u_model;
varying vec2 v_uv;
varying vec3 v_normal;
void main() {
	v_uv = a_uv;
	v_normal = (u_model * vec4(a_normal, 0.0)).xyz;
	gl_Position = u_mvp * vec4(a_pos, 1.0);
}
`

shader_src_frag :: `
#ifdef GL_ES
precision mediump float;
#endif
uniform sampler2D u_tex;
uniform vec3 u_light_dir;
varying vec2 v_uv;
varying vec3 v_normal;
void main() {
	vec3 base = texture2D(u_tex, v_uv).rgb;
	float diff = max(dot(normalize(v_normal), normalize(u_light_dir)), 0.0);
	gl_FragColor = vec4(base * (0.38 + 0.80 * diff), 1.0);
}
`

compile_shader :: proc(type: u32, src: string) -> u32 {
	shader := glCreateShader(type)
	csrc := strings.clone_to_cstring(src, context.temp_allocator)
	glShaderSource(shader, 1, &csrc, nil)
	glCompileShader(shader)
	ok: i32
	glGetShaderiv(shader, GL_COMPILE_STATUS, &ok)
	if ok == 0 {
		log_buf: [1024]u8
		log_len: i32
		glGetShaderInfoLog(shader, size_of(log_buf), &log_len, &log_buf[0])
		fmt.eprintln("shader compile failed:", string(log_buf[:log_len]))
		return 0
	}
	return shader
}

setup :: proc() -> bool {
	if err := wind.init("wind-wasm-cube", {.OpenGL}); err != .None {
		fmt.eprintln("failed to initialize wind")
		return false
	}
	win, _ = wind.create_window("wind wasm cube", 100, 100, 800, 600, {.OpenGL})
	if win == nil {
		fmt.eprintln("failed to create window")
		return false
	}
	fill_viewport(win)
	wind.window_make_current_opengl(win)
	load_all_gl()

	vs := compile_shader(GL_VERTEX_SHADER, shader_src_vert)
	fs := compile_shader(GL_FRAGMENT_SHADER, shader_src_frag)
	if vs == 0 || fs == 0 {return false}
	program = glCreateProgram()
	glAttachShader(program, vs)
	glAttachShader(program, fs)
	glLinkProgram(program)
	linked: i32
	glGetProgramiv(program, GL_LINK_STATUS, &linked)
	glDeleteShader(vs)
	glDeleteShader(fs)
	if linked == 0 {
		fmt.eprintln("shader link failed")
		return false
	}
	loc_mvp = glGetUniformLocation(program, "u_mvp")
	loc_model = glGetUniformLocation(program, "u_model")
	loc_tex = glGetUniformLocation(program, "u_tex")
	loc_light = glGetUniformLocation(program, "u_light_dir")
	att_pos = glGetAttribLocation(program, "a_pos")
	att_normal = glGetAttribLocation(program, "a_normal")
	att_uv = glGetAttribLocation(program, "a_uv")

	verts: [24 * 8]f32
	indices: [36]u16
	build_cube(verts[:], indices[:])
	glGenBuffers(1, &vbo)
	glBindBuffer(GL_ARRAY_BUFFER, vbo)
	glBufferData(GL_ARRAY_BUFFER, int(size_of(verts)), rawptr(raw_data(verts[:])), GL_STATIC_DRAW)
	glGenBuffers(1, &ibo)
	glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, ibo)
	glBufferData(GL_ELEMENT_ARRAY_BUFFER, int(size_of(indices)), rawptr(raw_data(indices[:])), GL_STATIC_DRAW)

	for f in 0 ..< 6 {
		px := make_texture_pixels(FACE_KINDS[f])
		glGenTextures(1, &textures[f])
		glBindTexture(GL_TEXTURE_2D, textures[f])
		glTexImage2D(GL_TEXTURE_2D, 0, i32(GL_RGBA), TEX_SIZE, TEX_SIZE, 0, GL_RGBA, GL_UNSIGNED_BYTE, rawptr(raw_data(px)))
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR_MIPMAP_LINEAR)
		glGenerateMipmap(GL_TEXTURE_2D)
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
		glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
		delete(px)
	}
	glEnable(GL_DEPTH_TEST)
	glDepthFunc(GL_LEQUAL)
	return true
}

teardown :: proc() {
	if program != 0 {glDeleteProgram(program)}
	if vbo != 0 {glDeleteBuffers(1, &vbo)}
	if ibo != 0 {glDeleteBuffers(1, &ibo)}
	if textures[0] != 0 {glDeleteTextures(6, &textures[0])}
	if win != nil {wind.window_destroy(win)}
	wind.destroy()
}

frame :: proc(dt: f64) -> bool {
	if win == nil {return false}
	wind.poll_events()
	for {
		e, ok := wind.window_check_event(win)
		if !ok {break}
		#partial switch ev in e {
		case wind.Key_Event:
			if ev.pressed && ev.key == .Escape {
				wind.window_set_should_close(win, true)
			}
		case wind.Mouse_Button_Event:
			if ev.button == .Left {
				dragging = ev.pressed
				if mx, my, ok := wind.window_mouse(win); ok {
					last_mx, last_my = mx, my
				}
			}
		case wind.Mouse_Motion_Event:
			if dragging {
				yaw += f32(ev.x - last_mx) * 0.01
				pitch = clamp(pitch - f32(ev.y - last_my) * 0.01, -1.4, 1.4)
			}
			last_mx, last_my = ev.x, ev.y
		case wind.Mouse_Scroll_Event:
			dist = clamp(dist - ev.dy * 0.25, 1.6, 8.0)
		}
	}
	if wind.window_should_close(win) {return false}

	dt32 := f32(clamp(dt, 0, 0.1))
	if !dragging {yaw += dt32 * 0.55}

	sync_backing_store(win)
	w, h := framebuffer_size(win)
	if w <= 0 || h <= 0 {return true}
	glViewport(0, 0, w, h)
	glClearColor(0.09, 0.10, 0.14, 1.0)
	glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT)

	aspect := f32(w) / f32(h)
	proj := mat_perspective(math.PI / 4, aspect, 0.1, 100)
	model := mat_mul(mat_translate(0, 0, -dist), mat_mul(mat_rot_y(yaw), mat_rot_x(pitch)))
	mvp := mat_mul(proj, model)

	glUseProgram(program)
	glUniformMatrix4fv(loc_mvp, 1, false, &mvp[0])
	glUniformMatrix4fv(loc_model, 1, false, &model[0])
	glUniform3f(loc_light, 0.5, 0.85, 0.65)
	glUniform1i(loc_tex, 0)

	glBindBuffer(GL_ARRAY_BUFFER, vbo)
	glEnableVertexAttribArray(u32(att_pos))
	glEnableVertexAttribArray(u32(att_normal))
	glEnableVertexAttribArray(u32(att_uv))
	stride := i32(8 * size_of(f32))
	glVertexAttribPointer(u32(att_pos), 3, GL_FLOAT, false, stride, rawptr(uintptr(0)))
	glVertexAttribPointer(u32(att_normal), 3, GL_FLOAT, false, stride, rawptr(uintptr(3 * size_of(f32))))
	glVertexAttribPointer(u32(att_uv), 2, GL_FLOAT, false, stride, rawptr(uintptr(6 * size_of(f32))))
	glBindBuffer(GL_ELEMENT_ARRAY_BUFFER, ibo)

	glActiveTexture(GL_TEXTURE0)
	for f in 0 ..< 6 {
		glBindTexture(GL_TEXTURE_2D, textures[f])
		glDrawElements(GL_TRIANGLES, 6, GL_UNSIGNED_SHORT, rawptr(uintptr(f * 6 * size_of(u16))))
	}
	glDisableVertexAttribArray(u32(att_pos))
	glDisableVertexAttribArray(u32(att_normal))
	glDisableVertexAttribArray(u32(att_uv))

	wind.window_swap_buffers_opengl(win)
	return true
}

@(export)
step :: proc(delta_time: f64) -> bool {
	return frame(delta_time)
}

main :: proc() {
	if !setup() {return}

	when ODIN_ARCH == .wasm32 {
		// nop
	} else {
		defer teardown()
		last := time.now()
		for {
			now := time.now()
			dt := f64(time.since(last)) / f64(time.Second)
			last = now
			if !frame(dt) {break}
			time.sleep(5 * time.Millisecond)
		}
	}
}
