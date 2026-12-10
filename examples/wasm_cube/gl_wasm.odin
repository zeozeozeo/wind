#+build js

package main

import webgl "vendor:wasm/WebGL"
import glm "core:math/linalg/glsl"
import wasm_js "core:sys/wasm/js"
import wind "../.."
import "core:fmt"

fill_viewport :: proc(win: ^wind.Window) {
	if win == nil {return}
	src := wind.window_source(win)
	if src == nil || len(src.canvas) == 0 {return}
	script := fmt.aprintf(
		"var c=document.getElementById(%q);if(c){{c.__wind_inner_w=window.innerWidth;c.__wind_inner_h=window.innerHeight;}}",
		src.canvas,
	)
	defer delete(script)
	wasm_js.evaluate(script)
	w := i32(wasm_js.get_element_key_f64(src.canvas, "__wind_inner_w"))
	h := i32(wasm_js.get_element_key_f64(src.canvas, "__wind_inner_h"))
	if w > 0 && h > 0 {
		wind.window_resize(win, w, h)
	}
}

w_ClearColor :: proc "c" (r, g, b, a: f32) { webgl.ClearColor(r, g, b, a) }
w_Clear :: proc "c" (mask: u32) { webgl.Clear(mask) }
w_Viewport :: proc "c" (x, y, w, h: i32) { webgl.Viewport(x, y, w, h) }
w_Enable :: proc "c" (cap: u32) { webgl.Enable(webgl.Enum(cap)) }
w_DepthFunc :: proc "c" (f: u32) { webgl.DepthFunc(webgl.Enum(f)) }

w_GenBuffers :: proc "c" (n: i32, buffers: ^u32) {
	bp := ([^]u32)(buffers)
	for i in 0 ..< n {bp[i] = u32(webgl.CreateBuffer())}
}
w_BindBuffer :: proc "c" (target: u32, buffer: u32) {
	webgl.BindBuffer(webgl.Enum(target), webgl.Buffer(buffer))
}
w_BufferData :: proc "c" (target: u32, size: int, data: rawptr, usage: u32) {
	webgl.BufferData(webgl.Enum(target), size, data, webgl.Enum(usage))
}
w_DeleteBuffers :: proc "c" (n: i32, buffers: ^u32) {
	bp := ([^]u32)(buffers)
	for i in 0 ..< n {webgl.DeleteBuffer(webgl.Buffer(bp[i]))}
}

w_GenTextures :: proc "c" (n: i32, textures: ^u32) {
	tp := ([^]u32)(textures)
	for i in 0 ..< n {tp[i] = u32(webgl.CreateTexture())}
}
w_BindTexture :: proc "c" (target: u32, texture: u32) {
	webgl.BindTexture(webgl.Enum(target), webgl.Texture(texture))
}
w_DeleteTextures :: proc "c" (n: i32, textures: ^u32) {
	tp := ([^]u32)(textures)
	for i in 0 ..< n {webgl.DeleteTexture(webgl.Texture(tp[i]))}
}
w_TexImage2D :: proc "c" (target: u32, level: i32, internal_format: i32, w, h: i32, border: i32, format: u32, type: u32, pixels: rawptr) {
	// All our uploads are RGBA8, hence w*h*4 bytes.
	webgl.TexImage2D(webgl.Enum(target), level, webgl.Enum(internal_format), w, h, border, webgl.Enum(format), webgl.Enum(type), int(w * h * 4), pixels)
}
w_GenerateMipmap :: proc "c" (target: u32) { webgl.GenerateMipmap(webgl.Enum(target)) }
w_TexParameteri :: proc "c" (target: u32, pname: u32, param: i32) {
	webgl.TexParameteri(webgl.Enum(target), webgl.Enum(pname), param)
}
w_ActiveTexture :: proc "c" (texture: u32) { webgl.ActiveTexture(webgl.Enum(texture)) }

w_CreateShader :: proc "c" (type: u32) -> u32 {
	return u32(webgl.CreateShader(webgl.Enum(type)))
}
w_ShaderSource :: proc "c" (shader: u32, count: i32, sources: ^cstring, lengths: ^i32) {
	_ = count
	_ = lengths
	webgl.ShaderSource(webgl.Shader(shader), []string{string(sources^)})
}
w_CompileShader :: proc "c" (shader: u32) { webgl.CompileShader(webgl.Shader(shader)) }
w_GetShaderiv :: proc "c" (shader: u32, pname: u32, params: ^i32) {
	params^ = webgl.GetShaderiv(webgl.Shader(shader), webgl.Enum(pname))
}
w_DeleteShader :: proc "c" (shader: u32) { webgl.DeleteShader(webgl.Shader(shader)) }
w_GetShaderInfoLog :: proc "c" (shader: u32, bufsize: i32, length: ^i32, infolog: ^u8) {
	buf := ([^]u8)(infolog)[:bufsize]
	s := webgl.GetShaderInfoLog(webgl.Shader(shader), buf)
	length^ = i32(len(s))
}

w_CreateProgram :: proc "c" () -> u32 { return u32(webgl.CreateProgram()) }
w_AttachShader :: proc "c" (program, shader: u32) {
	webgl.AttachShader(webgl.Program(program), webgl.Shader(shader))
}
w_LinkProgram :: proc "c" (program: u32) { webgl.LinkProgram(webgl.Program(program)) }
w_GetProgramiv :: proc "c" (program: u32, pname: u32, params: ^i32) {
	params^ = webgl.GetProgramParameter(webgl.Program(program), webgl.Enum(pname))
}
w_DeleteProgram :: proc "c" (program: u32) { webgl.DeleteProgram(webgl.Program(program)) }
w_UseProgram :: proc "c" (program: u32) { webgl.UseProgram(webgl.Program(program)) }

w_GetUniformLocation :: proc "c" (program: u32, name: cstring) -> i32 {
	return webgl.GetUniformLocation(webgl.Program(program), string(name))
}
w_GetAttribLocation :: proc "c" (program: u32, name: cstring) -> i32 {
	return webgl.GetAttribLocation(webgl.Program(program), string(name))
}
w_UniformMatrix4fv :: proc "c" (location: i32, count: i32, transpose: bool, value: ^f32) {
	_ = count
	_ = transpose
	arr: [16]f32
	vp := ([^]f32)(value)
	for i in 0 ..< 16 {arr[i] = vp[i]}
	webgl.UniformMatrix4fv(location, transmute(glm.mat4)(arr))
}
w_Uniform1i :: proc "c" (location: i32, v: i32) { webgl.Uniform1i(location, v) }
w_Uniform3f :: proc "c" (location: i32, x, y, z: f32) { webgl.Uniform3f(location, x, y, z) }

w_EnableVertexAttribArray :: proc "c" (index: u32) { webgl.EnableVertexAttribArray(i32(index)) }
w_DisableVertexAttribArray :: proc "c" (index: u32) { webgl.DisableVertexAttribArray(i32(index)) }
w_VertexAttribPointer :: proc "c" (index: u32, size: i32, type: u32, normalized: bool, stride: i32, pointer: rawptr) {
	webgl.VertexAttribPointer(i32(index), int(size), webgl.Enum(type), normalized, int(stride), uintptr(pointer))
}
w_DrawElements :: proc "c" (mode: u32, count: i32, type: u32, indices: rawptr) {
	webgl.DrawElements(webgl.Enum(mode), int(count), webgl.Enum(type), indices)
}

load_all_gl :: proc() {
	glClearColor = w_ClearColor
	glClear = w_Clear
	glViewport = w_Viewport
	glEnable = w_Enable
	glDepthFunc = w_DepthFunc
	glGenBuffers = w_GenBuffers
	glBindBuffer = w_BindBuffer
	glBufferData = w_BufferData
	glDeleteBuffers = w_DeleteBuffers
	glGenTextures = w_GenTextures
	glBindTexture = w_BindTexture
	glDeleteTextures = w_DeleteTextures
	glTexImage2D = w_TexImage2D
	glTexParameteri = w_TexParameteri
	glGenerateMipmap = w_GenerateMipmap
	glActiveTexture = w_ActiveTexture
	glCreateShader = w_CreateShader
	glShaderSource = w_ShaderSource
	glCompileShader = w_CompileShader
	glGetShaderiv = w_GetShaderiv
	glGetShaderInfoLog = w_GetShaderInfoLog
	glDeleteShader = w_DeleteShader
	glCreateProgram = w_CreateProgram
	glAttachShader = w_AttachShader
	glLinkProgram = w_LinkProgram
	glGetProgramiv = w_GetProgramiv
	glDeleteProgram = w_DeleteProgram
	glUseProgram = w_UseProgram
	glGetUniformLocation = w_GetUniformLocation
	glGetAttribLocation = w_GetAttribLocation
	glUniformMatrix4fv = w_UniformMatrix4fv
	glUniform1i = w_Uniform1i
	glUniform3f = w_Uniform3f
	glEnableVertexAttribArray = w_EnableVertexAttribArray
	glDisableVertexAttribArray = w_DisableVertexAttribArray
	glVertexAttribPointer = w_VertexAttribPointer
	glDrawElements = w_DrawElements
}

@(private = "file")
backing_css_w, backing_css_h: i32

sync_backing_store :: proc(win: ^wind.Window) {
	if win == nil {return}
	cw, ch := wind.window_size(win)
	if cw <= 0 || ch <= 0 {return}
	if cw == backing_css_w && ch == backing_css_h {return}
	backing_css_w, backing_css_h = cw, ch
	src := wind.window_source(win)
	if src == nil || len(src.canvas) == 0 {return}
	script := fmt.aprintf(
		"var c=document.getElementById(%q);if(c){{var d=window.devicePixelRatio||1;c.width=Math.round(window.innerWidth*d);c.height=Math.round(window.innerHeight*d);}}",
		src.canvas,
	)
	defer delete(script)
	wasm_js.evaluate(script)
}

framebuffer_size :: proc(win: ^wind.Window) -> (w, h: i32) {
	if win == nil {return wind.window_size(win)}
	src := wind.window_source(win)
	if src == nil || len(src.canvas) == 0 {return wind.window_size(win)}
	bw := i32(wasm_js.get_element_key_f64(src.canvas, "width"))
	bh := i32(wasm_js.get_element_key_f64(src.canvas, "height"))
	if bw <= 0 || bh <= 0 {return wind.window_size(win)}
	return bw, bh
}
