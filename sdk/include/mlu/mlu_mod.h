#pragma once

/* The game calls a mod DLL's MluModMain once, after every name has its number. The table only
   grows, so check api->size before calling anything newer than the version you built against. */

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define MLU_API_VERSION 8

#ifdef _WIN32
#define MLU_EXPORT __declspec(dllexport)
#else
#define MLU_EXPORT
#endif

typedef struct MluWorld MluWorld;

/* set_block flags, the same bits the game uses */
#define MLU_UPDATE_NEIGHBORS 1
#define MLU_UPDATE_CLIENTS 2
#define MLU_UPDATE_ALL 3

/* One column-major chunk: blocks[(x * 16 + z) * height + y], x and z from 0 to 15 */
typedef struct MluChunk
{
	int chunk_x;
	int chunk_z;
	int height;
	uint16_t *blocks;
	uint8_t *data;
	uint8_t *biomes; /* [z * 16 + x], 256 entries */
} MluChunk;

/* A dimension's terrain. build_chunk and biome_at can run on several threads at once with the
   same state, so they must only read it. decorate runs on the server thread with the world. */
typedef struct MluGenerator
{
	void *(*create)(int64_t seed);
	void (*destroy)(void *self);
	void (*build_chunk)(void *self, MluChunk *chunk);
	int (*biome_at)(void *self, int x, int z);
	void (*decorate)(void *self, MluWorld *world, int chunk_x, int chunk_z, int64_t seed);
} MluGenerator;

/* Adds to a vanilla dimension's chunk once the game has decorated it, on the server thread. Like the
   game's own decoration it reaches 8 to 23 blocks past the chunk's corner, so it never needs a chunk that
   isn't made yet. seed is the same for the same world and chunk */
typedef void (*MluDecorateFn)(MluWorld *world, int chunk_x, int chunk_z, int64_t seed, void *context);

/* Grows the sapling at x, y, z, which has already been taken out. Returns 0 if nothing grew */
typedef int (*MluGrowFn)(MluWorld *world, int x, int y, int z, int64_t seed, void *context);

/* Something next to the block at x, y, z changed. power is the strongest signal reaching it, 0 to 15 */
typedef void (*MluRedstoneFn)(MluWorld *world, int x, int y, int z, int power, void *context);

/* A player or mob. It's only valid until the hook that was given it returns */
typedef struct MluEntity MluEntity;

/* Hook events. Hooks run on the server thread. A hook that returns 1 stops what its event says */
#define MLU_EVENT_TICK 0          /* every server tick, world is the Overworld */
#define MLU_EVENT_PLAYER_JOIN 1
#define MLU_EVENT_PLAYER_LEAVE 2
#define MLU_EVENT_BLOCK_PLACED 3
#define MLU_EVENT_BLOCK_BROKEN 4  /* block and data are what was there */
#define MLU_EVENT_BLOCK_USED 5    /* stops the block's own use */
#define MLU_EVENT_ENTITY_HURT 6   /* stops the damage */
#define MLU_EVENT_ENTITY_KILLED 7
#define MLU_EVENT_ITEM_USED 8     /* stops the item's own use */
#define MLU_EVENT_ITEM_USED_ON 9  /* stops the item's own use on the block */
#define MLU_EVENT_ITEM_HIT 10     /* the item in hand hit other */
#define MLU_EVENT_COMMAND 11      /* a chat line starting with a slash. Return 1 when it was yours */
/* Version 6 */
#define MLU_EVENT_ENTITY_TICK 12      /* after every entity's tick, so narrow it and keep it quick */
#define MLU_EVENT_ENTITY_SPAWN 13     /* stops it joining the world. Players join with PLAYER_JOIN */
#define MLU_EVENT_EXPLOSION 14        /* stops it. x, y, z are its middle, amount its power, entity what set it off */
#define MLU_EVENT_NEIGHBOR_CHANGED 15 /* block and data are the block that heard it */
#define MLU_EVENT_CRAFTED 16          /* the player took amount of item out of a crafting grid */
#define MLU_EVENT_PICKED_UP 17        /* stops the player picking up amount of item */
#define MLU_EVENT_ENTITY_INTERACT 18  /* the player used other. Stops the use */
#define MLU_EVENT_PLAYER_DIED 19      /* other is whoever killed them */
#define MLU_EVENT_PLAYER_RESPAWNED 20
#define MLU_EVENT_CHUNK_GENERATED 21  /* x and z are the chunk's, once it's decorated */
#define MLU_EVENT_WORLD_LOADED 22
#define MLU_EVENT_WORLD_SAVED 23
/* Version 8. A hook narrows these to one screen by its name */
#define MLU_EVENT_SCREEN_ACTION 24    /* data is the button's or text box's number, text the box's text */
#define MLU_EVENT_SCREEN_CLOSED 25
#define MLU_EVENT_COUNT 26

/* Fields an event doesn't use are 0 */
typedef struct MluEvent
{
	int type;
	MluWorld *world;
	MluEntity *entity; /* the player, or the mob that was hurt or killed */
	MluEntity *other;  /* whoever did the hurting or killing, or what the item hit */
	int x, y, z;
	int face;
	int block;
	int data;          /* the block's data, or for item events the item's */
	int item;
	float amount;      /* damage */
	int64_t tick;
	const char *text;  /* the command line without its slash */
} MluEvent;

typedef int (*MluHookFn)(const MluEvent *event, void *context);

/* What a goal steers. Goals that share one take turns by priority, lowest first, like the game's own */
#define MLU_GOAL_MOVE 1
#define MLU_GOAL_LOOK 2
#define MLU_GOAL_JUMP 4

/* A goal a DLL gives a mod mob, run on the server thread with the mob that has it. can_start is asked
   every few ticks while the goal isn't running. tick returns 0 once it's done. start, tick and stop may
   be NULL, and a goal without a tick runs for one go */
typedef struct MluGoal
{
	int (*can_start)(MluEntity *mob, void *context);
	void (*start)(MluEntity *mob, void *context);
	int (*tick)(MluEntity *mob, void *context);
	void (*stop)(MluEntity *mob, void *context);
	int controls;
} MluGoal;

/* Version 7. A model block's or a mod mob's own geometry, drawn on top of its boxes. Blocks are drawn
   on the threads that build chunks, several at once, so a drawer must only read what it shares */
typedef struct MluTess MluTess;
/* x, y, z and data are the block's. The item has 0, 0, 0 and data 2, the turn that shows a block's
   front. Positions are in blocks from the block's corner and uv in sixteenths of the texture. Turning
   by data is up to the drawer */
typedef void (*MluBlockDrawFn)(MluTess *tess, int x, int y, int z, int data, void *context);
/* bob is the mob's age in ticks. Positions are in the sixteenths its model's boxes use, uv in pixels
   of its texture. The mob is only for reading */
typedef void (*MluMobDrawFn)(MluTess *tess, MluEntity *mob, float bob, void *context);

typedef struct MluScreen MluScreen;

typedef struct MluApi
{
	uint32_t version;
	uint32_t size;

	void (*log)(const char *text);

	/* "mod:name" or "minecraft:name", -1 for a name nothing answers to */
	int (*block_id)(const char *name);
	int (*item_id)(const char *name);
	int (*biome_id)(const char *name);
	int (*dimension_id)(const char *name);

	int (*set_generator)(const char *dimension, const MluGenerator *generator);
	int (*set_grower)(const char *block, MluGrowFn grow, void *context);

	int (*get_block)(MluWorld *world, int x, int y, int z);
	int (*get_data)(MluWorld *world, int x, int y, int z);
	void (*set_block)(MluWorld *world, int x, int y, int z, int block, int data, int flags);
	/* The first air block above the ground, the same as the game's heightmap */
	int (*height_at)(MluWorld *world, int x, int z);
	int64_t (*world_seed)(MluWorld *world);
	int (*world_height)(MluWorld *world);

	/* Slots in the container at x, y, z, 0 when there's no container there */
	int (*container_size)(MluWorld *world, int x, int y, int z);
	int (*set_container_item)(MluWorld *world, int x, int y, int z, int slot, int item, int count, int data);
	/* The entity's save id, "Skeleton" or "Zombie" */
	int (*set_spawner)(MluWorld *world, int x, int y, int z, const char *entity);
	int (*item_max_stack)(int item);

	/* Version 2 */
	int (*set_redstone)(const char *block, MluRedstoneFn changed, void *context);
	int (*power_at)(MluWorld *world, int x, int y, int z);

	/* Version 3. name narrows a hook to one block, item, entity save id ("Zombie") or command word,
	   whichever its event is about. NULL hears all of them, except for commands, which need a word */
	int (*add_hook)(int event, const char *name, MluHookFn hook, void *context);

	/* Text calls copy into out and return the length, 0 when there's nothing */
	int (*entity_type)(MluEntity *entity, char *out, int size); /* the save id, "Player" for players */
	int (*entity_name)(MluEntity *entity, char *out, int size); /* a player's name or a mob's name tag */
	MluWorld *(*entity_world)(MluEntity *entity);
	void (*entity_pos)(MluEntity *entity, double *x, double *y, double *z);
	void (*teleport)(MluEntity *entity, double x, double y, double z);
	float (*health)(MluEntity *entity); /* 0 for anything that isn't alive */
	void (*set_health)(MluEntity *entity, float health);
	/* What doesn't fit in the inventory drops at the player's feet */
	int (*give_item)(MluEntity *player, int item, int count, int data);
	void (*tell)(MluEntity *player, const char *text);
	/* The new entity's id, 0 when the save id is unknown */
	int (*spawn_entity)(MluWorld *world, const char *type, double x, double y, double z);
	/* A mod sound's number, -1 for a name no mod has */
	int (*sound_id)(const char *name);
	/* Heard by every player in range, like a block's own sounds */
	void (*play_sound)(MluWorld *world, int sound, double x, double y, double z, float volume, float pitch);

	/* Version 4. dimension is "minecraft:overworld". Runs only in worlds that have the mod on */
	int (*set_decorator)(const char *dimension, MluDecorateFn decorate, void *context);

	/* Version 5. mob is a mod mob's save id, "mod:name". The game copies the goal. It only runs in
	   worlds that have the DLL's mod on */
	int (*add_goal)(const char *mob, int priority, const MluGoal *goal, void *context);
	/* The same number for as long as the entity lives, so a DLL can keep its own state for a mob */
	int (*entity_id)(MluEntity *entity);
	/* Steering a mob. move_to returns 0 when there's no path */
	int (*move_to)(MluEntity *mob, double x, double y, double z, double speed);
	void (*look_at)(MluEntity *mob, double x, double y, double z);
	void (*set_target)(MluEntity *mob, MluEntity *target); /* NULL forgets it */
	MluEntity *(*target)(MluEntity *mob);
	/* A hit with the mob's own attack damage. 1 when it landed */
	int (*attack)(MluEntity *mob, MluEntity *target);
	MluEntity *(*nearest_player)(MluEntity *mob, double range);

	/* Version 7. block is one of a mod's "model" blocks, mob a mod mob's save id */
	int (*set_block_drawer)(const char *block, MluBlockDrawFn draw, void *context);
	int (*set_mob_drawer)(const char *mob, MluMobDrawFn draw, void *context);
	/* One of the textures the block's file names, "mod:name", for the quads after it. Anything else is
	   the block's own texture */
	void (*tess_texture)(MluTess *tess, const char *name);
	void (*tess_colour)(MluTess *tess, float r, float g, float b);
	/* Four corners of x, y, z, u, v, counter-clockwise seen from the front */
	void (*tess_quad)(MluTess *tess, const float *corners);

	/* Version 8. A screen of the DLL's own, in its own pixels like the game's 176 by 166 chest. It's
	   built, then shown to one player, which frees it. Its slots come first in its numbering */
	MluScreen *(*screen_new)(const char *name, const char *title, int width, int height, int slots);
	/* "mod:name" is textures/gui/name.png in that mod, drawn over the whole screen */
	void (*screen_background)(MluScreen *screen, const char *texture);
	void (*screen_label)(MluScreen *screen, int x, int y, const char *text, uint32_t colour);
	void (*screen_button)(MluScreen *screen, int id, int x, int y, int width, int height, const char *text);
	void (*screen_text_box)(MluScreen *screen, int id, int x, int y, int width, int height, const char *text, int max_length);
	/* An 18 pixel square for one of the screen's own slots */
	void (*screen_slot)(MluScreen *screen, int slot, int x, int y);
	/* The player's 36 slots laid out the way the game's screens have them */
	void (*screen_inventory)(MluScreen *screen, int x, int y);
	/* 0 for anything that isn't a player. Closes whatever the player had open */
	int (*show_screen)(MluEntity *player, MluScreen *screen);
	void (*free_screen)(MluScreen *screen);
	/* The open screen's own slots. 0 when the player has no mod screen open */
	int (*screen_item)(MluEntity *player, int slot, int *item, int *count, int *data);
	int (*set_screen_item)(MluEntity *player, int slot, int item, int count, int data);
	void (*close_screen)(MluEntity *player);

	/* The player's HUD, by numbers of the DLL's own, in the HUD's pixels. A negative x or y counts
	   back from the right or bottom edge. Setting a number again replaces it */
	void (*hud_text)(MluEntity *player, int id, int x, int y, const char *text, uint32_t colour);
	void (*hud_bar)(MluEntity *player, int id, int x, int y, int width, int height, float fill, uint32_t colour);
	void (*hud_icon)(MluEntity *player, int id, int x, int y, int width, int height, const char *texture);
	void (*hud_remove)(MluEntity *player, int id);
} MluApi;

typedef int (*MluModMainFn)(const MluApi *api);

#ifdef __cplusplus
}
#endif
