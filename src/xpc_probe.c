#include <stdio.h>
#include <string.h>
#include <pwd.h>
#include <xpc/xpc.h>

static int connection(void)
{
    xpc_connection_t conn;
    xpc_object_t msg;
    xpc_object_t reply;

    conn = xpc_connection_create_mach_service("com.apple.cfprefsd.daemon", NULL, 0);
    xpc_connection_set_event_handler(conn, ^(xpc_object_t event) { (void)event; });
    xpc_connection_resume(conn);

    msg = xpc_dictionary_create(NULL, NULL, 0);
    reply = xpc_connection_send_message_with_reply_sync(conn, msg);
    printf("xpc_connection -> cfprefsd: got a %s back\n",
           xpc_get_type(reply) == XPC_TYPE_ERROR ? "error" : "reply");
    return 0;
}

int main(int argc, char **argv)
{
    const char *name = argc > 1 ? argv[1] : "root";
    struct passwd *pw;

    if (strcmp(name, "--connection") == 0) {
        return connection();
    }

    pw = getpwnam(name);
    if (pw == NULL) {
        fprintf(stderr, "no such user: %s\n", name);
        return 1;
    }

    printf("%s -> uid=%d gid=%d dir=%s shell=%s\n",
           pw->pw_name, pw->pw_uid, pw->pw_gid, pw->pw_dir, pw->pw_shell);
    return 0;
}
