package main

import mu "vendor:microui"

ATLAS_SIZE :: 128

draw_microui :: proc(
	gl: ^GL_Functions,
	ctx: ^mu.Context,
	atlas_texture: u32,
	width, height: i32,
	pixel_width, pixel_height: i32,
) {
	if width <= 0 || height <= 0 || pixel_width <= 0 || pixel_height <= 0 {return}
	scale_x := f32(pixel_width) / f32(width)
	scale_y := f32(pixel_height) / f32(height)

	gl.Viewport(0, 0, pixel_width, pixel_height)
	gl.MatrixMode(GL_PROJECTION)
	gl.LoadIdentity()
	gl.Ortho(0, f64(width), f64(height), 0, -1, 1)
	gl.MatrixMode(GL_MODELVIEW)
	gl.LoadIdentity()

	gl.Disable(GL_DEPTH_TEST)
	gl.Enable(GL_BLEND)
	gl.BlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
	gl.Enable(GL_SCISSOR_TEST)
	gl.Disable(GL_TEXTURE_2D)

	command: ^mu.Command
	for {
		variant, ok := mu.next_command_iterator(ctx, &command)
		if !ok {break}

		switch cmd in variant {
		case ^mu.Command_Clip:
			x := i32(f32(cmd.rect.x) * scale_x)
			y := pixel_height - i32(f32(cmd.rect.y + cmd.rect.h) * scale_y)
			w := i32(f32(cmd.rect.w) * scale_x)
			h := i32(f32(cmd.rect.h) * scale_y)
			gl.Scissor(x, y, w, h)
		case ^mu.Command_Rect:
			gl.Disable(GL_TEXTURE_2D)
			draw_quad(gl, cmd.rect.x, cmd.rect.y, cmd.rect.w, cmd.rect.h, 0, 0, 0, 0, cmd.color)
		case ^mu.Command_Text:
			gl.Enable(GL_TEXTURE_2D)
			gl.BindTexture(GL_TEXTURE_2D, atlas_texture)
			draw_text(gl, cmd.font, cmd.str, cmd.pos, cmd.color)
		case ^mu.Command_Icon:
			gl.Enable(GL_TEXTURE_2D)
			gl.BindTexture(GL_TEXTURE_2D, atlas_texture)
			draw_icon(gl, cmd.id, cmd.rect, cmd.color)
		case ^mu.Command_Jump:
		}
	}

	gl.Disable(GL_SCISSOR_TEST)
	gl.Disable(GL_TEXTURE_2D)
}

draw_text :: proc(gl: ^GL_Functions, font: mu.Font, text: string, pos: mu.Vec2, color: mu.Color) {
	font_index := int(uintptr(font))
	x := pos.x
	for ch in text {
		glyph := min(int(ch), 127)
		index := font_index + glyph
		if index < 0 || index >= len(ATLAS) {
			continue
		}
		region := ATLAS[index]
		if region.w > 0 && region.h > 0 {
			u0 := f32(region.x) / ATLAS_SIZE
			v0 := f32(region.y) / ATLAS_SIZE
			u1 := f32(region.x + region.w) / ATLAS_SIZE
			v1 := f32(region.y + region.h) / ATLAS_SIZE
			draw_quad(gl, x, pos.y, region.w, region.h, u0, v0, u1, v1, color)
		}
		x += region.w
	}
}

draw_icon :: proc(gl: ^GL_Functions, id: mu.Icon, rect: mu.Rect, color: mu.Color) {
	index := int(id)
	if index < 0 || index >= len(ATLAS) {return}
	region := ATLAS[index]
	if region.w <= 0 || region.h <= 0 {return}
	u0 := f32(region.x) / ATLAS_SIZE
	v0 := f32(region.y) / ATLAS_SIZE
	u1 := f32(region.x + region.w) / ATLAS_SIZE
	v1 := f32(region.y + region.h) / ATLAS_SIZE
	x := rect.x + (rect.w - region.w) / 2
	y := rect.y + (rect.h - region.h) / 2
	draw_quad(gl, x, y, region.w, region.h, u0, v0, u1, v1, color)
}

draw_quad :: proc(gl: ^GL_Functions, x, y, w, h: i32, u0, v0, u1, v1: f32, color: mu.Color) {
	gl.Color4ub(color.r, color.g, color.b, color.a)
	gl.Begin(GL_TRIANGLES)

	gl.TexCoord2f(u0, v0)
	gl.Vertex2f(f32(x), f32(y))
	gl.TexCoord2f(u1, v0)
	gl.Vertex2f(f32(x + w), f32(y))
	gl.TexCoord2f(u1, v1)
	gl.Vertex2f(f32(x + w), f32(y + h))

	gl.TexCoord2f(u0, v0)
	gl.Vertex2f(f32(x), f32(y))
	gl.TexCoord2f(u1, v1)
	gl.Vertex2f(f32(x + w), f32(y + h))
	gl.TexCoord2f(u0, v1)
	gl.Vertex2f(f32(x), f32(y + h))

	gl.End()
}

upload_atlas :: proc(gl: ^GL_Functions) -> u32 {
	pixels := make([]u8, ATLAS_SIZE * ATLAS_SIZE * 4)
	defer delete(pixels)
	for i in 0 ..< ATLAS_SIZE * ATLAS_SIZE {
		pixels[i * 4 + 0] = 255
		pixels[i * 4 + 1] = 255
		pixels[i * 4 + 2] = 255
		pixels[i * 4 + 3] = mu.default_atlas_alpha[i]
	}

	texture: u32
	gl.GenTextures(1, &texture)
	gl.BindTexture(GL_TEXTURE_2D, texture)
	gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, i32(GL_NEAREST))
	gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, i32(GL_NEAREST))
	gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, i32(GL_CLAMP_TO_EDGE))
	gl.TexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, i32(GL_CLAMP_TO_EDGE))
	gl.PixelStorei(GL_UNPACK_ALIGNMENT, 1)
	gl.TexImage2D(
		GL_TEXTURE_2D,
		0,
		i32(GL_RGBA),
		ATLAS_SIZE,
		ATLAS_SIZE,
		0,
		GL_RGBA,
		GL_UNSIGNED_BYTE,
		raw_data(pixels),
	)
	gl.TexEnvi(GL_TEXTURE_ENV, GL_TEXTURE_ENV_MODE, i32(GL_MODULATE))
	return texture
}
