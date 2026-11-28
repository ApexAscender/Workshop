# Workshop

Mods and texture packs for Legacy Unbound, made by players. The game's Workshop screen lists what's
in `index.json` here and installs it with one click.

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

## Versions

When a pull request is merged, each pack whose version isn't out yet is built and released, and
`index.json` is written again from the releases. Don't edit `index.json` by hand.

A version is only ever built once. A pull request that changes a pack has to raise its version, and
the check on it says so if it doesn't.

## Licence

Everything here is under the GPL 3.0 in `LICENSE`, so a pack you add is too.
