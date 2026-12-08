package main

import wind "../.."
import "core:fmt"
import "core:mem"
import "core:os"
import "core:time"
import vk "vendor:vulkan"

VERT_SPV :: #load("triangle.vert.spv")
FRAG_SPV :: #load("triangle.frag.spv")

MAX_U64 :: ~u64(0)

App :: struct {
	window:              ^wind.Window,
	instance:            vk.Instance,
	surface:             vk.SurfaceKHR,
	physical:            vk.PhysicalDevice,
	device:              vk.Device,
	queue:               vk.Queue,
	queue_family:        u32,
	swapchain:           vk.SwapchainKHR,
	swapchain_format:    vk.Format,
	swapchain_extent:    vk.Extent2D,
	render_pass:         vk.RenderPass,
	pipeline_layout:     vk.PipelineLayout,
	pipeline:            vk.Pipeline,
	command_pool:        vk.CommandPool,
	command_buffer:      vk.CommandBuffer,
	image_available:     vk.Semaphore,
	render_finished:     vk.Semaphore,
	in_flight:           vk.Fence,
	images:              []vk.Image,
	views:               []vk.ImageView,
	framebuffers:        []vk.Framebuffer,
	framebuffer_resized: bool,
}

main :: proc() {
	if err := wind.init("wind-vulkan-example"); err != .None {
		fmt.eprintfln("wind.init failed: %v", err)
		os.exit(1)
	}
	defer wind.destroy()

	win, werr := wind.create_window("Wind + Vulkan", 80, 80, 960, 640)
	if werr != .None {
		fmt.eprintln("failed to create window")
		os.exit(1)
	}
	defer wind.window_destroy(win)

	app := App {
		window = win,
	}
	if !setup(&app) {
		fmt.eprintln("vulkan setup failed")
		os.exit(1)
	}
	defer teardown(&app)

	wind.window_set_exit_key(win, .Escape)

	for !wind.window_should_close(win) {
		wind.poll_events()
		for {
			event, ok := wind.window_check_event(win)
			if !ok {break}
			#partial switch e in event {
			case wind.Window_Close_Event:
				wind.window_set_should_close(win, true)
			case wind.Window_Update_Event:
				if e.type == .Window_Resized {
					app.framebuffer_resized = true
				}
			case wind.Key_Event:
				if e.pressed && e.key == .Escape {
					wind.window_set_should_close(win, true)
				}
			}
		}

		w, h := wind.window_size(win)
		if w <= 0 || h <= 0 {
			time.sleep(10 * time.Millisecond)
			continue
		}
		if !draw_frame(&app) {break}
	}

	vk.DeviceWaitIdle(app.device)
}

// ---------------------------------------------------------------------------
// Setup
// ---------------------------------------------------------------------------

setup :: proc(app: ^App) -> bool {
	get_instance_proc_addr := wind.instance_proc_address_vulkan(nil, "vkGetInstanceProcAddr")
	if get_instance_proc_addr == nil {
		fmt.eprintln("could not load vkGetInstanceProcAddr")
		return false
	}
	vk.load_proc_addresses_global(get_instance_proc_addr)

	surface_extensions := wind.required_instance_extensions_vulkan()
	if len(surface_extensions) == 0 {
		fmt.eprintln("backend exposes no Vulkan surface extension")
		return false
	}
	extensions := make([dynamic]cstring, 0, len(surface_extensions) + 1)
	defer delete(extensions)
	append(&extensions, cstring("VK_KHR_surface"))
	for extension in surface_extensions {
		append(&extensions, extension)
	}

	app_info := vk.ApplicationInfo {
		sType              = .APPLICATION_INFO,
		pApplicationName   = "wind vulkan example",
		applicationVersion = vk.MAKE_VERSION(1, 0, 0),
		pEngineName        = "wind",
		engineVersion      = vk.MAKE_VERSION(1, 0, 0),
		apiVersion         = vk.API_VERSION_1_0,
	}
	create_info := vk.InstanceCreateInfo {
		sType                   = .INSTANCE_CREATE_INFO,
		pApplicationInfo        = &app_info,
		enabledExtensionCount   = u32(len(extensions)),
		ppEnabledExtensionNames = raw_data(extensions),
	}
	if result := vk.CreateInstance(&create_info, nil, &app.instance); result != .SUCCESS {
		fmt.eprintfln("vkCreateInstance: %v", result)
		return false
	}

	surface, result := wind.window_create_surface_vulkan(
		app.window,
		wind.Vulkan_Instance(rawptr(app.instance)),
	)
	if result != wind.VULKAN_SUCCESS {
		fmt.eprintfln("vkCreate*SurfaceKHR: %v", result)
		return false
	}
	app.surface = vk.SurfaceKHR(u64(surface))

	vk.load_proc_addresses_instance(app.instance)

	if !pick_physical_device(app) {
		fmt.eprintln("no Vulkan device with graphics + presentation support")
		return false
	}
	if !create_device(app) {
		return false
	}
	if !create_swapchain(app) {
		return false
	}
	if !create_render_pass(app) {
		return false
	}
	if !create_pipeline_layout(app) {
		return false
	}
	if !create_pipeline(app) {
		return false
	}
	if !create_framebuffers(app) {
		return false
	}
	if !create_commands_and_sync(app) {
		return false
	}
	return true
}

pick_physical_device :: proc(app: ^App) -> bool {
	count: u32
	if vk.EnumeratePhysicalDevices(app.instance, &count, nil) != .SUCCESS || count == 0 {
		return false
	}
	devices := make([]vk.PhysicalDevice, count)
	defer delete(devices)
	vk.EnumeratePhysicalDevices(app.instance, &count, raw_data(devices))

	for device in devices[:count] {
		family_count: u32
		vk.GetPhysicalDeviceQueueFamilyProperties(device, &family_count, nil)
		if family_count == 0 {continue}
		families := make([]vk.QueueFamilyProperties, family_count)
		vk.GetPhysicalDeviceQueueFamilyProperties(device, &family_count, raw_data(families))

		for i in 0 ..< int(family_count) {
			if .GRAPHICS not_in families[i].queueFlags {continue}
			supported: b32
			if vk.GetPhysicalDeviceSurfaceSupportKHR(device, u32(i), app.surface, &supported) !=
			   .SUCCESS {continue}
			if !supported {continue}

			app.physical = device
			app.queue_family = u32(i)
			delete(families)
			return true
		}
		delete(families)
	}
	return false
}

create_device :: proc(app: ^App) -> bool {
	priority: f32 = 1.0
	queue_info := vk.DeviceQueueCreateInfo {
		sType            = .DEVICE_QUEUE_CREATE_INFO,
		queueFamilyIndex = app.queue_family,
		queueCount       = 1,
		pQueuePriorities = &priority,
	}
	extensions := [1]cstring{cstring(vk.KHR_SWAPCHAIN_EXTENSION_NAME)}
	create_info := vk.DeviceCreateInfo {
		sType                   = .DEVICE_CREATE_INFO,
		queueCreateInfoCount    = 1,
		pQueueCreateInfos       = &queue_info,
		enabledExtensionCount   = 1,
		ppEnabledExtensionNames = &extensions[0],
	}
	if result := vk.CreateDevice(app.physical, &create_info, nil, &app.device);
	   result != .SUCCESS {
		fmt.eprintfln("vkCreateDevice: %v", result)
		return false
	}
	vk.load_proc_addresses_device(app.device)
	vk.GetDeviceQueue(app.device, app.queue_family, 0, &app.queue)
	return true
}

create_swapchain :: proc(app: ^App) -> bool {
	capabilities: vk.SurfaceCapabilitiesKHR
	if vk.GetPhysicalDeviceSurfaceCapabilitiesKHR(app.physical, app.surface, &capabilities) !=
	   .SUCCESS {
		return false
	}

	format_count: u32
	vk.GetPhysicalDeviceSurfaceFormatsKHR(app.physical, app.surface, &format_count, nil)
	if format_count == 0 {return false}
	formats := make([]vk.SurfaceFormatKHR, format_count)
	defer delete(formats)
	vk.GetPhysicalDeviceSurfaceFormatsKHR(
		app.physical,
		app.surface,
		&format_count,
		raw_data(formats),
	)

	chosen := formats[0]
	srgb_fallback := formats[0]
	have_unorm := false
	for format in formats {
		if format.colorSpace != .SRGB_NONLINEAR {continue}
		if format.format == .B8G8R8A8_UNORM || format.format == .R8G8B8A8_UNORM {
			chosen = format
			have_unorm = true
			break
		}
		if format.format == .B8G8R8A8_SRGB {
			srgb_fallback = format
		}
	}
	if !have_unorm {
		chosen = srgb_fallback
	}

	present_mode_count: u32
	vk.GetPhysicalDeviceSurfacePresentModesKHR(app.physical, app.surface, &present_mode_count, nil)
	present_modes := make([]vk.PresentModeKHR, present_mode_count)
	defer delete(present_modes)
	vk.GetPhysicalDeviceSurfacePresentModesKHR(
		app.physical,
		app.surface,
		&present_mode_count,
		raw_data(present_modes),
	)
	present_mode := vk.PresentModeKHR.FIFO // always supported
	for mode in present_modes {
		if mode == .MAILBOX {
			present_mode = mode
			break
		}
	}

	extent := capabilities.currentExtent
	if extent.width == ~u32(0) || extent.height == ~u32(0) {
		width, height, _ := wind.window_pixel_size(app.window)
		extent.width = clamp(
			u32(width),
			capabilities.minImageExtent.width,
			capabilities.maxImageExtent.width,
		)
		extent.height = clamp(
			u32(height),
			capabilities.minImageExtent.height,
			capabilities.maxImageExtent.height,
		)
	}
	if extent.width == 0 || extent.height == 0 {return false}

	image_count := capabilities.minImageCount + 1
	if capabilities.maxImageCount > 0 && image_count > capabilities.maxImageCount {
		image_count = capabilities.maxImageCount
	}

	create_info := vk.SwapchainCreateInfoKHR {
		sType            = .SWAPCHAIN_CREATE_INFO_KHR,
		surface          = app.surface,
		minImageCount    = image_count,
		imageFormat      = chosen.format,
		imageColorSpace  = chosen.colorSpace,
		imageExtent      = extent,
		imageArrayLayers = 1,
		imageUsage       = {.COLOR_ATTACHMENT},
		imageSharingMode = .EXCLUSIVE,
		preTransform     = capabilities.currentTransform,
		compositeAlpha   = {.OPAQUE},
		presentMode      = present_mode,
		clipped          = true,
		oldSwapchain     = 0,
	}
	if result := vk.CreateSwapchainKHR(app.device, &create_info, nil, &app.swapchain);
	   result != .SUCCESS {
		fmt.eprintfln("vkCreateSwapchainKHR: %v", result)
		return false
	}
	app.swapchain_format = chosen.format
	app.swapchain_extent = extent

	image_count = 0
	vk.GetSwapchainImagesKHR(app.device, app.swapchain, &image_count, nil)
	app.images = make([]vk.Image, image_count)
	vk.GetSwapchainImagesKHR(app.device, app.swapchain, &image_count, raw_data(app.images))

	app.views = make([]vk.ImageView, image_count)
	for image, index in app.images {
		view_info := vk.ImageViewCreateInfo {
			sType = .IMAGE_VIEW_CREATE_INFO,
			image = image,
			viewType = .D2,
			format = app.swapchain_format,
			components = {},
			subresourceRange = {
				aspectMask = {.COLOR},
				baseMipLevel = 0,
				levelCount = 1,
				baseArrayLayer = 0,
				layerCount = 1,
			},
		}
		if result := vk.CreateImageView(app.device, &view_info, nil, &app.views[index]);
		   result != .SUCCESS {
			fmt.eprintfln("vkCreateImageView: %v", result)
			return false
		}
	}
	return true
}

create_render_pass :: proc(app: ^App) -> bool {
	attachment := vk.AttachmentDescription {
		format         = app.swapchain_format,
		samples        = {._1},
		loadOp         = .CLEAR,
		storeOp        = .STORE,
		stencilLoadOp  = .DONT_CARE,
		stencilStoreOp = .DONT_CARE,
		initialLayout  = .UNDEFINED,
		finalLayout    = .PRESENT_SRC_KHR,
	}
	color_reference := vk.AttachmentReference {
		attachment = 0,
		layout     = .COLOR_ATTACHMENT_OPTIMAL,
	}
	subpass := vk.SubpassDescription {
		pipelineBindPoint    = .GRAPHICS,
		colorAttachmentCount = 1,
		pColorAttachments    = &color_reference,
	}
	dependency := vk.SubpassDependency {
		srcSubpass    = vk.SUBPASS_EXTERNAL,
		dstSubpass    = 0,
		srcStageMask  = {.COLOR_ATTACHMENT_OUTPUT},
		dstStageMask  = {.COLOR_ATTACHMENT_OUTPUT},
		dstAccessMask = {.COLOR_ATTACHMENT_WRITE},
	}
	create_info := vk.RenderPassCreateInfo {
		sType           = .RENDER_PASS_CREATE_INFO,
		attachmentCount = 1,
		pAttachments    = &attachment,
		subpassCount    = 1,
		pSubpasses      = &subpass,
		dependencyCount = 1,
		pDependencies   = &dependency,
	}
	if result := vk.CreateRenderPass(app.device, &create_info, nil, &app.render_pass);
	   result != .SUCCESS {
		fmt.eprintfln("vkCreateRenderPass: %v", result)
		return false
	}
	return true
}

create_pipeline_layout :: proc(app: ^App) -> bool {
	create_info := vk.PipelineLayoutCreateInfo {
		sType = .PIPELINE_LAYOUT_CREATE_INFO,
	}
	if result := vk.CreatePipelineLayout(app.device, &create_info, nil, &app.pipeline_layout);
	   result != .SUCCESS {
		fmt.eprintfln("vkCreatePipelineLayout: %v", result)
		return false
	}
	return true
}

create_pipeline :: proc(app: ^App) -> bool {
	vertex_words := spirv_words(VERT_SPV)
	defer delete(vertex_words)
	fragment_words := spirv_words(FRAG_SPV)
	defer delete(fragment_words)

	vertex_info := vk.ShaderModuleCreateInfo {
		sType    = .SHADER_MODULE_CREATE_INFO,
		codeSize = len(vertex_words) * 4,
		pCode    = raw_data(vertex_words),
	}
	fragment_info := vk.ShaderModuleCreateInfo {
		sType    = .SHADER_MODULE_CREATE_INFO,
		codeSize = len(fragment_words) * 4,
		pCode    = raw_data(fragment_words),
	}
	vertex_module, fragment_module: vk.ShaderModule
	if result := vk.CreateShaderModule(app.device, &vertex_info, nil, &vertex_module);
	   result != .SUCCESS {
		fmt.eprintfln("vkCreateShaderModule(vertex): %v", result)
		return false
	}
	defer vk.DestroyShaderModule(app.device, vertex_module, nil)
	if result := vk.CreateShaderModule(app.device, &fragment_info, nil, &fragment_module);
	   result != .SUCCESS {
		fmt.eprintfln("vkCreateShaderModule(fragment): %v", result)
		return false
	}
	defer vk.DestroyShaderModule(app.device, fragment_module, nil)

	stages := [2]vk.PipelineShaderStageCreateInfo {
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.VERTEX},
			module = vertex_module,
			pName = "main",
		},
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.FRAGMENT},
			module = fragment_module,
			pName = "main",
		},
	}
	vertex_input := vk.PipelineVertexInputStateCreateInfo {
		sType = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
	}
	input_assembly := vk.PipelineInputAssemblyStateCreateInfo {
		sType    = .PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		topology = .TRIANGLE_LIST,
	}
	viewport_state := vk.PipelineViewportStateCreateInfo {
		sType         = .PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		viewportCount = 1,
		scissorCount  = 1,
	}
	rasterization := vk.PipelineRasterizationStateCreateInfo {
		sType       = .PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		polygonMode = .FILL,
		cullMode    = {},
		frontFace   = .COUNTER_CLOCKWISE,
		lineWidth   = 1.0,
	}
	multisample := vk.PipelineMultisampleStateCreateInfo {
		sType                = .PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		rasterizationSamples = {._1},
	}
	blend_attachment := vk.PipelineColorBlendAttachmentState {
		colorWriteMask = {.R, .G, .B, .A},
	}
	color_blend := vk.PipelineColorBlendStateCreateInfo {
		sType           = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		attachmentCount = 1,
		pAttachments    = &blend_attachment,
	}
	dynamic_states := [2]vk.DynamicState{.VIEWPORT, .SCISSOR}
	dynamic_state := vk.PipelineDynamicStateCreateInfo {
		sType             = .PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		dynamicStateCount = 2,
		pDynamicStates    = &dynamic_states[0],
	}
	pipeline_info := vk.GraphicsPipelineCreateInfo {
		sType               = .GRAPHICS_PIPELINE_CREATE_INFO,
		stageCount          = 2,
		pStages             = &stages[0],
		pVertexInputState   = &vertex_input,
		pInputAssemblyState = &input_assembly,
		pViewportState      = &viewport_state,
		pRasterizationState = &rasterization,
		pMultisampleState   = &multisample,
		pColorBlendState    = &color_blend,
		pDynamicState       = &dynamic_state,
		layout              = app.pipeline_layout,
		renderPass          = app.render_pass,
		subpass             = 0,
	}
	if result := vk.CreateGraphicsPipelines(app.device, 0, 1, &pipeline_info, nil, &app.pipeline);
	   result != .SUCCESS {
		fmt.eprintfln("vkCreateGraphicsPipelines: %v", result)
		return false
	}
	return true
}

create_framebuffers :: proc(app: ^App) -> bool {
	app.framebuffers = make([]vk.Framebuffer, len(app.views))
	for view, index in app.views {
		create_info := vk.FramebufferCreateInfo {
			sType           = .FRAMEBUFFER_CREATE_INFO,
			renderPass      = app.render_pass,
			attachmentCount = 1,
			pAttachments    = &app.views[index],
			width           = app.swapchain_extent.width,
			height          = app.swapchain_extent.height,
			layers          = 1,
		}
		if result := vk.CreateFramebuffer(app.device, &create_info, nil, &app.framebuffers[index]);
		   result != .SUCCESS {
			fmt.eprintfln("vkCreateFramebuffer: %v", result)
			return false
		}
		_ = view
	}
	return true
}

create_commands_and_sync :: proc(app: ^App) -> bool {
	pool_info := vk.CommandPoolCreateInfo {
		sType            = .COMMAND_POOL_CREATE_INFO,
		flags            = {.RESET_COMMAND_BUFFER},
		queueFamilyIndex = app.queue_family,
	}
	if vk.CreateCommandPool(app.device, &pool_info, nil, &app.command_pool) != .SUCCESS {
		return false
	}
	allocate_info := vk.CommandBufferAllocateInfo {
		sType              = .COMMAND_BUFFER_ALLOCATE_INFO,
		commandPool        = app.command_pool,
		level              = .PRIMARY,
		commandBufferCount = 1,
	}
	if vk.AllocateCommandBuffers(app.device, &allocate_info, &app.command_buffer) != .SUCCESS {
		return false
	}

	semaphore_info := vk.SemaphoreCreateInfo {
		sType = .SEMAPHORE_CREATE_INFO,
	}
	if vk.CreateSemaphore(app.device, &semaphore_info, nil, &app.image_available) != .SUCCESS {
		return false
	}
	if vk.CreateSemaphore(app.device, &semaphore_info, nil, &app.render_finished) != .SUCCESS {
		return false
	}
	fence_info := vk.FenceCreateInfo {
		sType = .FENCE_CREATE_INFO,
		flags = {.SIGNALED},
	}
	if vk.CreateFence(app.device, &fence_info, nil, &app.in_flight) != .SUCCESS {
		return false
	}
	return true
}

// ---------------------------------------------------------------------------
// Frame
// ---------------------------------------------------------------------------

draw_frame :: proc(app: ^App) -> bool {
	vk.WaitForFences(app.device, 1, &app.in_flight, true, MAX_U64)

	image_index: u32
	acquire := vk.AcquireNextImageKHR(
		app.device,
		app.swapchain,
		MAX_U64,
		app.image_available,
		0,
		&image_index,
	)
	if acquire == .ERROR_OUT_OF_DATE_KHR {
		return recreate_swapchain(app)
	} else if acquire != .SUCCESS && acquire != .SUBOPTIMAL_KHR {
		fmt.eprintfln("vkAcquireNextImageKHR: %v", acquire)
		return false
	}
	vk.ResetFences(app.device, 1, &app.in_flight)

	record_command_buffer(app, image_index)

	wait_stage: vk.PipelineStageFlags = {.COLOR_ATTACHMENT_OUTPUT}
	submit := vk.SubmitInfo {
		sType                = .SUBMIT_INFO,
		waitSemaphoreCount   = 1,
		pWaitSemaphores      = &app.image_available,
		pWaitDstStageMask    = &wait_stage,
		commandBufferCount   = 1,
		pCommandBuffers      = &app.command_buffer,
		signalSemaphoreCount = 1,
		pSignalSemaphores    = &app.render_finished,
	}
	if result := vk.QueueSubmit(app.queue, 1, &submit, app.in_flight); result != .SUCCESS {
		fmt.eprintfln("vkQueueSubmit: %v", result)
		return false
	}

	present := vk.PresentInfoKHR {
		sType              = .PRESENT_INFO_KHR,
		waitSemaphoreCount = 1,
		pWaitSemaphores    = &app.render_finished,
		swapchainCount     = 1,
		pSwapchains        = &app.swapchain,
		pImageIndices      = &image_index,
	}
	present_result := vk.QueuePresentKHR(app.queue, &present)
	if present_result == .ERROR_OUT_OF_DATE_KHR ||
	   present_result == .SUBOPTIMAL_KHR ||
	   app.framebuffer_resized {
		app.framebuffer_resized = false
		return recreate_swapchain(app)
	} else if present_result != .SUCCESS {
		fmt.eprintfln("vkQueuePresentKHR: %v", present_result)
		return false
	}
	return true
}

record_command_buffer :: proc(app: ^App, image_index: u32) {
	vk.ResetCommandBuffer(app.command_buffer, {})
	begin := vk.CommandBufferBeginInfo {
		sType = .COMMAND_BUFFER_BEGIN_INFO,
	}
	vk.BeginCommandBuffer(app.command_buffer, &begin)

	clear_value := vk.ClearValue {
		color = vk.ClearColorValue{float32 = {0.02, 0.02, 0.03, 1.0}},
	}
	begin_info := vk.RenderPassBeginInfo {
		sType = .RENDER_PASS_BEGIN_INFO,
		renderPass = app.render_pass,
		framebuffer = app.framebuffers[image_index],
		renderArea = {offset = {0, 0}, extent = app.swapchain_extent},
		clearValueCount = 1,
		pClearValues = &clear_value,
	}
	vk.CmdBeginRenderPass(app.command_buffer, &begin_info, .INLINE)
	vk.CmdBindPipeline(app.command_buffer, .GRAPHICS, app.pipeline)

	viewport := vk.Viewport {
		width    = f32(app.swapchain_extent.width),
		height   = f32(app.swapchain_extent.height),
		minDepth = 0,
		maxDepth = 1,
	}
	vk.CmdSetViewport(app.command_buffer, 0, 1, &viewport)
	scissor := vk.Rect2D {
		offset = {0, 0},
		extent = app.swapchain_extent,
	}
	vk.CmdSetScissor(app.command_buffer, 0, 1, &scissor)

	vk.CmdDraw(app.command_buffer, 3, 1, 0, 0)

	vk.CmdEndRenderPass(app.command_buffer)
	vk.EndCommandBuffer(app.command_buffer)
}

recreate_swapchain :: proc(app: ^App) -> bool {
	vk.DeviceWaitIdle(app.device)
	destroy_swapchain(app)
	if !create_swapchain(app) ||
	   !create_render_pass(app) ||
	   !create_pipeline(app) ||
	   !create_framebuffers(app) {
		fmt.eprintln("swapchain recreation failed")
		return false
	}
	return true
}

// ---------------------------------------------------------------------------
// Teardown
// ---------------------------------------------------------------------------

destroy_swapchain :: proc(app: ^App) {
	for framebuffer in app.framebuffers {
		vk.DestroyFramebuffer(app.device, framebuffer, nil)
	}
	delete(app.framebuffers)
	app.framebuffers = nil

	for view in app.views {
		vk.DestroyImageView(app.device, view, nil)
	}
	delete(app.views)
	app.views = nil
	delete(app.images)
	app.images = nil

	if app.pipeline != 0 {
		vk.DestroyPipeline(app.device, app.pipeline, nil)
		app.pipeline = 0
	}
	if app.render_pass != 0 {
		vk.DestroyRenderPass(app.device, app.render_pass, nil)
		app.render_pass = 0
	}
	if app.swapchain != 0 {
		vk.DestroySwapchainKHR(app.device, app.swapchain, nil)
		app.swapchain = 0
	}
}

teardown :: proc(app: ^App) {
	if app.device != nil {
		vk.DeviceWaitIdle(app.device)
	}

	destroy_swapchain(app)

	if app.pipeline_layout != 0 {
		vk.DestroyPipelineLayout(app.device, app.pipeline_layout, nil)
	}
	if app.image_available != 0 {
		vk.DestroySemaphore(app.device, app.image_available, nil)
	}
	if app.render_finished != 0 {
		vk.DestroySemaphore(app.device, app.render_finished, nil)
	}
	if app.in_flight != 0 {
		vk.DestroyFence(app.device, app.in_flight, nil)
	}
	if app.command_pool != 0 {
		vk.DestroyCommandPool(app.device, app.command_pool, nil)
	}
	if app.device != nil {
		vk.DestroyDevice(app.device, nil)
	}
	if app.surface != 0 {
		vk.DestroySurfaceKHR(app.instance, app.surface, nil)
	}
	if app.instance != nil {
		vk.DestroyInstance(app.instance, nil)
	}
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

spirv_words :: proc(bytes: []u8) -> []u32 {
	assert(len(bytes) % 4 == 0)
	words := make([]u32, len(bytes) / 4)
	copy(mem.slice_to_bytes(words), bytes)
	return words
}
