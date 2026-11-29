// One pass of a shader pack. Include this at the top of every pass:
//
//     #version 450
//     #extension GL_GOOGLE_include_directive : require
//     #include "mlu_shader.glsl"
//
// and build it with glslangValidator -V -I<sdk>/include/mlu pass.comp -o shaders/pass.spv
//
// A pass runs once for every pixel of its output, which covers the whole screen at the pass's
// scale. Every image here covers the whole screen too, so one uv reads the same spot in all of them.

#ifndef MLU_SHADER_GLSL
#define MLU_SHADER_GLSL

layout(local_size_x = 8, local_size_y = 8) in;

layout(binding = 0) uniform sampler2D mluColor;   // the pass before, or the frame for the first pass
layout(binding = 1) uniform sampler2D mluDepth;   // 0 is the sky, nearer is more
layout(binding = 2, rgba16f) uniform writeonly image2D mluOut;
layout(binding = 3) uniform sampler2D mluScene;   // the frame before the pack
layout(binding = 4) uniform sampler2D mluHistory; // the pack's own output last frame
layout(binding = 6) uniform sampler2D mluRead0;   // the passes this one "reads", in order
layout(binding = 7) uniform sampler2D mluRead1;
layout(binding = 8) uniform sampler2D mluRead2;
layout(binding = 9) uniform sampler2D mluRead3;

layout(binding = 5, std140) uniform MluFrame
{
	mat4 projection;        // of the depth buffer
	mat4 projectionInverse;
	mat4 view;              // world directions to the camera's, with the eye at the origin
	mat4 viewInverse;
	vec4 eye;               // the eye's place in the world
	vec4 sun;               // the sun's direction in the world, w is how high it is from -1 to 1
	vec4 moon;
	vec4 viewport;          // this player's part of the screen as x, y, width, height from 0 to 1
	vec4 screen;            // the screen's width and height in pixels, then one over each
	vec4 time;              // seconds, frames, the time of day from 0 to 1, world ticks
	vec4 weather;           // rain, thunder, the sky's brightness, the light where the eye is
	vec4 fog;               // the fog's colour, then how far it starts in blocks
	ivec4 state;            // dimension, 1 under water or 2 in lava, 1 when path traced, the player
	vec4 options[8];        // shaderpack.json's options in order, four to a vec4
} mlu;

layout(push_constant) uniform MluPass
{
	ivec4 rect;             // the pixels of mluOut this dispatch covers
	ivec4 info;             // the pass's place in the list, the player
} mluPass;

// This invocation's pixel in mluOut and its screen uv. False outside this player's part
bool mluPixel(out ivec2 pixel, out vec2 uv)
{
	ivec2 local = ivec2(gl_GlobalInvocationID.xy);
	pixel = mluPass.rect.xy + local;
	uv = (vec2(pixel) + 0.5) / vec2(imageSize(mluOut));
	return local.x < mluPass.rect.z && local.y < mluPass.rect.w;
}

void mluWrite(ivec2 pixel, vec4 colour)
{
	imageStore(mluOut, pixel, colour);
}

float mluOption(int index)
{
	return mlu.options[index >> 2][index & 3];
}

// From a screen uv to this player's own uv, which the projection works in
vec2 mluViewportUV(vec2 uv)
{
	return (uv - mlu.viewport.xy) / mlu.viewport.zw;
}

bool mluIsSky(vec2 uv)
{
	return texture(mluDepth, uv).r <= 0.0;
}

// The point under uv in the camera's space, in blocks
vec3 mluViewPosition(vec2 uv)
{
	vec2 local = mluViewportUV(uv);
	vec2 ndc = vec2(local.x * 2.0 - 1.0, 1.0 - local.y * 2.0);
	vec4 p = mlu.projectionInverse * vec4(ndc, texture(mluDepth, uv).r, 1.0);
	return p.xyz / p.w;
}

float mluDistance(vec2 uv)
{
	return length(mluViewPosition(uv));
}

// Where the point under uv is in the world
vec3 mluWorldPosition(vec2 uv)
{
	return (vec4(mluViewPosition(uv), 0.0) * mlu.view).xyz + mlu.eye.xyz;
}

// The direction from the eye through uv, in the world, for the sky
vec3 mluWorldDirection(vec2 uv)
{
	vec2 local = mluViewportUV(uv);
	vec2 ndc = vec2(local.x * 2.0 - 1.0, 1.0 - local.y * 2.0);
	vec4 p = mlu.projectionInverse * vec4(ndc, 1.0, 1.0);
	return normalize((vec4(p.xyz / p.w, 0.0) * mlu.view).xyz);
}

#endif
