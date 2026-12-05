#include <stdio.h>
#include <stdlib.h>
#include <xpc/xpc.h>

#define DYLD_INTERPOSE(_replacement, _replacee) \
    __attribute__((used)) static struct { \
        const void *replacement; \
        const void *replacee; \
    } _interpose_##_replacee __attribute__((section("__DATA,__interpose"))) = { \
        (const void *)(unsigned long)&_replacement, \
        (const void *)(unsigned long)&_replacee \
    };

typedef void *xpc_pipe_t;

int xpc_pipe_routine(xpc_pipe_t pipe, xpc_object_t request, xpc_object_t *reply);

static void dump(const char *tag, xpc_object_t obj)
{
    char *text = xpc_copy_description(obj);
    fprintf(stderr, "%s %s\n", tag, text);
    free(text);
}

int spy_xpc_pipe_routine(xpc_pipe_t pipe, xpc_object_t request, xpc_object_t *reply)
{
    int rc;

    dump("xpc >>", request);
    rc = xpc_pipe_routine(pipe, request, reply);
    if (rc == 0 && reply != NULL && *reply != NULL) {
        dump("xpc <<", *reply);
    }
    return rc;
}

DYLD_INTERPOSE(spy_xpc_pipe_routine, xpc_pipe_routine)
