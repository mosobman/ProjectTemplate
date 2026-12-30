package main

import "core:fmt"
import "core:slice"
import "core:strings"
import sdl "vendor:sdl3"
import "core:encoding/json"
import utils "utils"

shader_log :: proc(format: string, args: ..any) {
	message := fmt.ctprintf(format, ..args)
	sdl.Log("%s", message)
}

get_shader_extension :: proc(format: sdl.GPUShaderFormatFlag) -> string {
	#partial switch format {
	case .SPIRV: return ".spv"
	case .MSL:   return ".msl"
	case .DXIL:  return ".dxil"
	}
	return ".???"
}

get_shader_stage :: proc(stage: sdl.GPUShaderStage) -> string {
	switch stage {
	case .VERTEX:   return "vertex"
	case .FRAGMENT: return "fragment"
	}
	return "compute"
}

ShaderInOut :: struct {
	location: u32    `json:"location"`,
	name:     string `json:"name"`,
	type:     string `json:"type"`,
}

GraphicsShaderReflection :: struct {
	entrypoint:       string        `json:"entrypoint"`,
	samplers:         u32           `json:"samplers"`,
	storage_textures: u32           `json:"storage_textures"`,
	storage_buffers:  u32           `json:"storage_buffers"`,
	uniform_buffers:  u32           `json:"uniform_buffers"`,
	inputs:           []ShaderInOut `json:"inputs"`,
	outputs:          []ShaderInOut `json:"outputs"`,
}

parse_graphics_shader_json :: proc(json_path: ..string, allocator := context.allocator) -> (refl: GraphicsShaderReflection, ok: bool) {
	contents, size := utils.load_asset(..json_path)
	if contents == nil do return refl, false
	defer sdl.free(contents)

	refl.entrypoint = "main"

	json_bytes := slice.from_ptr(cast(^byte)contents, int(size))
	err := json.unmarshal(json_bytes, &refl, allocator=allocator)
	return refl, err == nil
}

load_graphics_shader :: proc(app: ^AppContext, graphics_shader_name: cstring, shader_stage: sdl.GPUShaderStage) -> (graphics_shader: ^sdl.GPUShader, reflection: GraphicsShaderReflection) {
	shader_name := string(graphics_shader_name)
	sdl.Log(fmt.ctprintf("[Shader] Begin load: {} {}", shader_name, get_shader_stage(shader_stage)))
	ext := get_shader_extension(app.shader_format)
	stage := get_shader_stage(shader_stage)

	code, size := utils.load_asset("shaders/graphics/", shader_name, fmt.tprintf("%s%s", stage, ext))
	if code == nil {
		sdl.Log(fmt.ctprintf("Failed to load {} shader: %s", shader_stage, graphics_shader_name))
		return
	}
	defer sdl.free(code)
	sdl.Log(fmt.ctprintf("Loaded %M of {} shader '{}'", size, shader_stage, graphics_shader_name))

	refl, ok := parse_graphics_shader_json("shaders/graphics/", shader_name, fmt.tprintf("%s%s", stage, ".json"))
	if !ok {
		sdl.Log(fmt.ctprintf("Failed to parse {} JSON: {}", shader_stage, graphics_shader_name))
		return
	}
	sdl.Log(fmt.ctprintf("[Shader] Reflection {}/{}: samplers={} storageTextures={} storageBuffers={} uniforms={} inputs={} outputs={}", shader_name, stage, refl.samplers, refl.storage_textures, refl.storage_buffers, refl.uniform_buffers, len(refl.inputs), len(refl.outputs)))

	entry_c := strings.clone_to_cstring(refl.entrypoint, context.temp_allocator)
	shader_info := sdl.GPUShaderCreateInfo{
		code                 = cast(^u8)code,
		code_size            = size,
		entrypoint           = entry_c,
		format               = {app.shader_format},
		stage                = shader_stage,
		num_samplers         = refl.samplers,
		num_storage_textures = refl.storage_textures,
		num_storage_buffers  = refl.storage_buffers,
		num_uniform_buffers  = refl.uniform_buffers,
	}

	sdl.Log(fmt.ctprintf("[Shader] Creating GPU shader {}/{} (format={})...", shader_name, stage, app.shader_format))
	shader := sdl.CreateGPUShader(app.gpu, shader_info)
	if shader == nil {
	shader_log("Failed to create {} shader {}: {}", shader_stage, graphics_shader_name, sdl.GetError())
	} else {
		sdl.Log("[Shader] GPU shader created: %p", shader)
	}
	graphics_shader = shader
	reflection = refl
	return
}

VertexAttributeBinding :: struct {
	buffer_slot:   u32,
	input_location: u32,
}

VertexBufferInputRate :: struct {
	buffer_slot: u32,
	input_rate:   sdl.GPUVertexInputRate,
}

shader_type_to_vertex_format :: proc(type_name: string) -> (
	format: sdl.GPUVertexElementFormat,
	size: u32,
	ok: bool,
) {
	switch type_name {
	case "float":
		return .FLOAT, 4, true
	case "float2":
		return .FLOAT2, 8, true
	case "float3":
		return .FLOAT3, 12, true
	case "float4":
		return .FLOAT4, 16, true

	case "int":
		return .INT, 4, true
	case "int2":
		return .INT2, 8, true
	case "int3":
		return .INT3, 12, true
	case "int4":
		return .INT4, 16, true

	case "uint":
		return .UINT, 4, true
	case "uint2":
		return .UINT2, 8, true
	case "uint3":
		return .UINT3, 12, true
	case "uint4":
		return .UINT4, 16, true

	case "half2":
		return .HALF2, 4, true
	case "half4":
		return .HALF4, 8, true
	}

	return .INVALID, 0, false
}

find_shader_io :: proc(
	ios: []ShaderInOut,
	location: u32,
) -> (^ShaderInOut, bool) {
	for _,i in ios {
		if ios[i].location == location {
			return &ios[i], true
		}
	}
	return nil, false
}

validate_graphics_interface :: proc(
	shader_name: cstring,
	vs: GraphicsShaderReflection,
	fs: GraphicsShaderReflection,
) -> bool {
	if len(vs.outputs) != len(fs.inputs) {
		sdl.Log(
			"Graphics shader '{}': VS output count ({}) does not match FS input count ({})",
			shader_name,
			len(vs.outputs),
			len(fs.inputs),
		)
		return false
	}

	for vs_output in vs.outputs {
		fs_input, ok := find_shader_io(fs.inputs, vs_output.location)
		if !ok {
			sdl.Log(
				"Graphics shader '{}': VS output location {} ({}) has no matching FS input",
				shader_name,
				vs_output.location,
				vs_output.type,
			)
			return false
		}

		if vs_output.type != fs_input.type {
			sdl.Log(
				"Graphics shader '{}': interface mismatch at location {}: VS outputs {}, FS expects {}",
				shader_name,
				vs_output.location,
				vs_output.type,
				fs_input.type,
			)
			return false
		}
	}

	return true
}

load_graphics_pipeline :: proc(
	app: ^AppContext,
	graphics_shader_name: cstring,

	vertex_attributes: []VertexAttributeBinding,
	vertex_buffer_input_rates: []VertexBufferInputRate,

	primitive_type: sdl.GPUPrimitiveType,
	rasterizer_state: sdl.GPURasterizerState,
	multisample_state: sdl.GPUMultisampleState,
	depth_stencil_state: sdl.GPUDepthStencilState,

	color_target_descriptions: []sdl.GPUColorTargetDescription,
	depth_stencil_format: sdl.GPUTextureFormat,
	has_depth_stencil_target: bool,

	props: sdl.PropertiesID=0,
) -> (
	pipeline: ^sdl.GPUGraphicsPipeline,
	reflection_vs, reflection_fs: GraphicsShaderReflection,
) {
	sdl.Log(fmt.ctprintf("[Pipeline] Begin graphics pipeline '{}': attrs={} bufferRates={} targets={} hasDepth={} depthFormat={}", graphics_shader_name, len(vertex_attributes), len(vertex_buffer_input_rates), len(color_target_descriptions), has_depth_stencil_target, depth_stencil_format))
	for target, target_index in color_target_descriptions {
		sdl.Log(fmt.ctprintf("[Pipeline]   color target {} format={}", target_index, target.format))
	}
	vert_shader, refl_vs := load_graphics_shader(
		app,
		graphics_shader_name,
		.VERTEX,
	)
	if vert_shader == nil {
		return
	}
	defer sdl.ReleaseGPUShader(app.gpu, vert_shader)

	frag_shader, refl_fs := load_graphics_shader(
		app,
		graphics_shader_name,
		.FRAGMENT,
	)
	if frag_shader == nil {
		return
	}
	defer sdl.ReleaseGPUShader(app.gpu, frag_shader)

	reflection_vs = refl_vs
	reflection_fs = refl_fs

	if !validate_graphics_interface(
		graphics_shader_name,
		refl_vs,
		refl_fs,
	) {
		return
	}

	if len(refl_fs.outputs) != len(color_target_descriptions) {
		sdl.Log(
			"Graphics shader '{}': fragment shader has {} outputs, but pipeline has {} color targets",
			graphics_shader_name,
			len(refl_fs.outputs),
			len(color_target_descriptions),
		)
		return
	}

	if len(vertex_attributes) != len(refl_vs.inputs) {
		sdl.Log(
			"Graphics shader '{}': vertex shader has {} inputs, but {} attribute bindings were supplied",
			graphics_shader_name,
			len(refl_vs.inputs),
			len(vertex_attributes),
		)
		return
	}

	for binding, i in vertex_attributes {
		for j in 0..<i {
			if vertex_attributes[j].input_location == binding.input_location {
				sdl.Log(
					"Graphics shader '{}': duplicate vertex input location {}",
					graphics_shader_name,
					binding.input_location,
				)
				return
			}
		}

		_, ok := find_shader_io(refl_vs.inputs, binding.input_location)
		if !ok {
			sdl.Log(
				"Graphics shader '{}': vertex input location {} does not exist in the vertex shader",
				graphics_shader_name,
				binding.input_location,
			)
			return
		}
	}

	for input in refl_vs.inputs {
		found := false

		for binding in vertex_attributes {
			if binding.input_location == input.location {
				found = true
				break
			}
		}

		if !found {
			sdl.Log(
				"Graphics shader '{}': vertex input location {} ({}) has no vertex buffer binding",
				graphics_shader_name,
				input.location,
				input.type,
			)
			return
		}
	}

	num_vertex_buffers := 0

	for binding, i in vertex_attributes {
		found := false

		for j in 0..<i {
			if vertex_attributes[j].buffer_slot == binding.buffer_slot {
				found = true
				break
			}
		}

		if !found {
			num_vertex_buffers += 1
		}
	}

	vertex_buffer_descriptions := make(
		[]sdl.GPUVertexBufferDescription,
		num_vertex_buffers,
		allocator=context.temp_allocator,
	)

	sdl_vertex_attributes := make(
		[]sdl.GPUVertexAttribute,
		len(vertex_attributes),
		allocator=context.temp_allocator,
	)

	vertex_buffer_count := 0

	for binding, i in vertex_attributes {
		input, _ := find_shader_io(refl_vs.inputs, binding.input_location)

		format, size, ok := shader_type_to_vertex_format(input.type)
		if !ok {
			sdl.Log(
				"Graphics shader '{}': unsupported vertex input type '{}' at location {}",
				graphics_shader_name,
				input.type,
				input.location,
			)
			return
		}

		buffer_index := -1

		for j in 0..<vertex_buffer_count {
			if vertex_buffer_descriptions[j].slot == binding.buffer_slot {
				buffer_index = j
				break
			}
		}

		if buffer_index < 0 {
			buffer_index = vertex_buffer_count
			vertex_buffer_count += 1

			input_rate := sdl.GPUVertexInputRate(.VERTEX)
			rate_found := false

			for rate in vertex_buffer_input_rates {
				if rate.buffer_slot == binding.buffer_slot {
					if rate_found {
						sdl.Log(
							"Graphics shader '{}': duplicate input-rate specification for vertex buffer slot {}",
							graphics_shader_name,
							binding.buffer_slot,
						)
						return
					}

					input_rate = rate.input_rate
					rate_found = true
				}
			}

			vertex_buffer_descriptions[buffer_index] = sdl.GPUVertexBufferDescription{
				slot               = binding.buffer_slot,
				pitch              = 0,
				input_rate         = input_rate,
				instance_step_rate = 0,
			}
		}

		offset := vertex_buffer_descriptions[buffer_index].pitch

		sdl_vertex_attributes[i] = sdl.GPUVertexAttribute{
			location    = binding.input_location,
			buffer_slot = binding.buffer_slot,
			format      = format,
			offset      = offset,
		}

		vertex_buffer_descriptions[buffer_index].pitch += size
	}

	vertex_input_state := sdl.GPUVertexInputState{
		vertex_buffer_descriptions = raw_data(vertex_buffer_descriptions),
		num_vertex_buffers         = u32(vertex_buffer_count),
		vertex_attributes          = raw_data(sdl_vertex_attributes),
		num_vertex_attributes      = u32(len(sdl_vertex_attributes)),
	}
	sdl.Log(fmt.ctprintf("[Pipeline] Vertex input layout: {} buffers, {} attributes", vertex_buffer_count, len(sdl_vertex_attributes)))
	for desc, desc_index in vertex_buffer_descriptions {
		sdl.Log(fmt.ctprintf("[Pipeline]   buffer {} slot={} pitch={} rate={}", desc_index, desc.slot, desc.pitch, desc.input_rate))
	}
	for attr, attr_index in sdl_vertex_attributes {
		sdl.Log(fmt.ctprintf("[Pipeline]   attribute {} location={} slot={} format={} offset={}", attr_index, attr.location, attr.buffer_slot, attr.format, attr.offset))
	}

	target_info := sdl.GPUGraphicsPipelineTargetInfo{
		color_target_descriptions = raw_data(color_target_descriptions),
		num_color_targets         = u32(len(color_target_descriptions)),
		depth_stencil_format      = depth_stencil_format,
		has_depth_stencil_target  = has_depth_stencil_target,
	}

	pipeline_info := sdl.GPUGraphicsPipelineCreateInfo{
		vertex_shader       = vert_shader,
		fragment_shader     = frag_shader,
		vertex_input_state  = vertex_input_state,
		primitive_type      = primitive_type,
		rasterizer_state    = rasterizer_state,
		multisample_state   = multisample_state,
		depth_stencil_state = depth_stencil_state,
		target_info         = target_info,
		props               = props,
	}

	sdl.Log(fmt.ctprintf("[Pipeline] Calling CreateGPUGraphicsPipeline('{}')", graphics_shader_name))
	pipeline = sdl.CreateGPUGraphicsPipeline(app.gpu, pipeline_info)

	if pipeline == nil {
		sdl.Log(
			"[Pipeline] CreateGPUGraphicsPipeline('{}') FAILED: {}",
			graphics_shader_name,
			sdl.GetError(),
		)
	} else {
	shader_log("[Pipeline] CreateGPUGraphicsPipeline('{}') succeeded: {}", graphics_shader_name, pipeline)
	}

	return
}
