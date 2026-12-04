#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>
#include <pwd.h>
#include <xpc/xpc.h>

@protocol Echo
- (void)echo:(NSString *)text reply:(void (^)(NSString *))reply;
@end

@interface EchoService : NSObject <Echo>
@end

@implementation EchoService
- (void)echo:(NSString *)text reply:(void (^)(NSString *))reply
{
    reply(text);
}
@end

@interface EchoDelegate : NSObject <NSXPCListenerDelegate>
@end

@implementation EchoDelegate
- (BOOL)listener:(NSXPCListener *)listener shouldAcceptNewConnection:(NSXPCConnection *)conn
{
    (void)listener;
    conn.exportedInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Echo)];
    conn.exportedObject = [EchoService new];
    [conn resume];
    return YES;
}
@end

static void result(int ok)
{
    printf("round trip: %s\n", ok ? "ok" : "failed");
}

static void run_pipe(void)
{
    result(getpwnam("root") != NULL);
}

static void run_connection(void)
{
    xpc_connection_t conn;
    xpc_object_t reply;

    conn = xpc_connection_create_mach_service("com.apple.cfprefsd.daemon", NULL, 0);
    xpc_connection_set_event_handler(conn, ^(xpc_object_t event) { (void)event; });
    xpc_connection_resume(conn);
    reply = xpc_connection_send_message_with_reply_sync(conn, xpc_dictionary_create(NULL, NULL, 0));
    result(xpc_get_type(reply) == XPC_TYPE_DICTIONARY);
    xpc_connection_cancel(conn);
}

static void run_connection_anon(void)
{
    xpc_connection_t listener = xpc_connection_create(NULL, NULL);
    xpc_connection_t client;
    xpc_object_t msg;
    xpc_object_t reply;
    const char *echo = NULL;

    xpc_connection_set_event_handler(listener, ^(xpc_object_t peer) {
        if (xpc_get_type(peer) != XPC_TYPE_CONNECTION) {
            return;
        }
        xpc_connection_set_event_handler(peer, ^(xpc_object_t in) {
            xpc_object_t out;
            if (xpc_get_type(in) != XPC_TYPE_DICTIONARY) {
                return;
            }
            out = xpc_dictionary_create_reply(in);
            xpc_dictionary_set_string(out, "echo", xpc_dictionary_get_string(in, "echo"));
            xpc_connection_send_message(peer, out);
        });
        xpc_connection_resume(peer);
    });
    xpc_connection_resume(listener);

    client = xpc_connection_create_from_endpoint(xpc_endpoint_create(listener));
    xpc_connection_set_event_handler(client, ^(xpc_object_t event) { (void)event; });
    xpc_connection_resume(client);

    msg = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(msg, "echo", "ping");
    reply = xpc_connection_send_message_with_reply_sync(client, msg);
    if (xpc_get_type(reply) == XPC_TYPE_DICTIONARY) {
        echo = xpc_dictionary_get_string(reply, "echo");
    }
    result(echo != NULL && strcmp(echo, "ping") == 0);
    xpc_connection_cancel(client);
    xpc_connection_cancel(listener);
}

static void run_nsxpc_anon(void)
{
    NSXPCListener *listener = [NSXPCListener anonymousListener];
    EchoDelegate *delegate = [EchoDelegate new];
    NSXPCConnection *conn;
    __block NSString *got = nil;
    id<Echo> proxy;

    listener.delegate = delegate;
    [listener resume];

    conn = [[NSXPCConnection alloc] initWithListenerEndpoint:listener.endpoint];
    conn.remoteObjectInterface = [NSXPCInterface interfaceWithProtocol:@protocol(Echo)];
    [conn resume];

    proxy = [conn synchronousRemoteObjectProxyWithErrorHandler:^(NSError *error) { (void)error; }];
    [proxy echo:@"ping" reply:^(NSString *text) { got = text; }];
    result([got isEqualToString:@"ping"]);

    [conn invalidate];
    [listener invalidate];
}

static void run_cfprefs(void)
{
    CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("AppleLanguages"),
                                                        kCFPreferencesAnyApplication);
    result(value != NULL);
    if (value != NULL) {
        CFRelease(value);
    }
}

int main(int argc, char **argv)
{
    @autoreleasepool {
        const char *mode = argc > 1 ? argv[1] : "";

        if (strcmp(mode, "idle") == 0) {
            printf("round trip: -\n");
        } else if (strcmp(mode, "pipe") == 0) {
            run_pipe();
        } else if (strcmp(mode, "connection") == 0) {
            run_connection();
        } else if (strcmp(mode, "connection-anon") == 0) {
            run_connection_anon();
        } else if (strcmp(mode, "nsxpc-anon") == 0) {
            run_nsxpc_anon();
        } else if (strcmp(mode, "cfprefs") == 0) {
            run_cfprefs();
        } else {
            fprintf(stderr, "usage: %s idle|pipe|connection|connection-anon|nsxpc-anon|cfprefs\n", argv[0]);
            return 2;
        }
    }
    return 0;
}
