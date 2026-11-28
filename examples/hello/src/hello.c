#include "mlu/mlu_mod.h"

static const MluApi *s_api;

static int Hello(const MluEvent *event, void *context)
{
	s_api->tell(event->entity, "Hello from the Workshop");
	return 1;
}

MLU_EXPORT int MluModMain(const MluApi *api)
{
	if (api->version < 3) return 1;
	s_api = api;
	return api->add_hook(MLU_EVENT_COMMAND, "hello", Hello, 0) ? 0 : 2;
}
