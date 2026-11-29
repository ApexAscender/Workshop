# Workshop

Mods, texture packs and shader packs for Legacy Unbound, made by players. The game's Workshop screen
lists what's in `index.json` here and installs it with one click.

## Adding a pack

Open a pull request that adds a folder to `packs/`, named after the pack's id. Ids are lower case
letters, digits, `_` and `-`, up to 32 of them.

A mod's folder is the mod itself, the same as it would sit in the game's `mods` folder: `mod.json`,
`blocks/`, `textures/` and so on. `id`, `name`, `version`, `authors` and `description` in `mod.json`
are what the Workshop shows.

A texture pack's folder has its `textures/` and a `pack.json`:

```json
{ "id": "softer", "name": "Softer", "version": "1.0.0", "authors": "Pip",
  "description": "Rounder, quieter colours." }
```

## Mods with code

A mod with code doesn't send a DLL. It sends the source, in `src/`, and names the DLL it wants in
`mod.json`:

```json
"native": "lanterns.dll"
```

The Workshop compiles every `.c` and `.cpp` file in `src/` against the game's headers in
`sdk/include`, the same way for every mod, on GitHub's own machines. There's no build script of
your own and no way to bring a DLL you built yourself, so the code in the pull request is the code
that runs. `examples/hello` is a complete mod with code, in sixteen lines.

The game only installs a mod's DLL if it's the exact file the Workshop built, and choosing Install
in the game is what allows it to run. A mod's code still runs with the player's rights, so read the
code in a pull request before merging it.

To build a pack the way the Workshop will, on a PC with Visual Studio's C++ tools:

```
./tools/build-pack.ps1 -Pack packs/lanterns -Out out
```

## Shader packs

A shader pack draws over the finished frame, before the HUD: colour grading, glow, haze, depth of
field, outlines, anything that works on the picture. Players pick one in Customization > Shader Pack
and set its options there. It needs the game's Vulkan renderer, and it draws with the path tracer on
or off.

Its folder has a `shaderpack.json` and its passes as GLSL in `src/`:

```json
{ "id": "evening", "name": "Evening", "version": "1.0.0", "authors": "Pip",
  "description": "Warm light and haze in the distance.",
  "passes": [
    { "shader": "bright", "scale": 0.5 },
    { "shader": "blur", "scale": 0.5 },
    { "shader": "grade", "reads": ["blur"] }
  ],
  "options": [
    { "id": "warmth", "name": "Warmth", "min": 0, "max": 1, "step": 0.05, "default": 0.5 },
    { "id": "vignette", "name": "Vignette", "type": "toggle", "default": true }
  ] }
```

Passes run in order, each once for every pixel of its own output, at its `scale` of the screen
(0.125 to 1). A pass reads the one before it, the frame as it was before the pack, depth, the pack's
own last frame and up to four earlier passes it names in `reads`. The last pass is what the player
sees. Up to 16 passes and 32 options.

Every pass starts the same way:

```glsl
#version 450
#extension GL_GOOGLE_include_directive : require
#include "mlu_shader.glsl"

void main()
{
	ivec2 pixel;
	vec2 uv;
	if (!mluPixel(pixel, uv))
		return;
	vec3 colour = texture(mluColor, uv).rgb;
	mluWrite(pixel, vec4(colour * vec3(1.0, 0.9, 0.8), 1.0));
}
```

`sdk/include/mlu/mlu_shader.glsl` says what each input holds: the camera, the eye, the sun, the time
of day, the weather, fog, whether the player is under water, and `mluOption(i)` for the options in
the order `shaderpack.json` lists them. `mluViewPosition`, `mluWorldPosition` and `mluDistance` turn
depth into a place, and `mluIsSky` says when there's nothing there.

Like a mod's DLL, a shader pack's SPIR-V is built here from `src/`, with
`glslangValidator -V -I sdk/include/mlu`, and a pack that brings its own `shaders/` is refused. The
game refuses a shader pack holding anything but json, SPIR-V, pictures and text, so a shader pack
can't carry code that runs on the PC. `examples/evening` is a complete one.

To try one while writing it, build it the Workshop's way and copy what lands in
`out/stage/<id>` into the game's `shaderpacks` folder. The game loads a pack again whenever its files
change, so a rebuild shows up straight away. `MinecraftClient.exe -shadercheck shaderpacks` prints
what the game thinks is wrong with each one. Building needs `glslangValidator` from the Vulkan SDK,
or set `GLSLANG` to one.

## Versions

When a pull request is merged, each pack whose version isn't out yet is built and released, and
`index.json` is written again from the releases. Don't edit `index.json` by hand.

A version is only ever built once. A pull request that changes a pack has to raise its version, and
the check on it says so if it doesn't.

## Licence

Everything here is under the GPL 3.0 in `LICENSE`, so a pack you add is too.
