#import <Foundation/Foundation.h>
#import <Network/Network.h>
#import <dispatch/dispatch.h>
#include <stdbool.h>
#import "check.h"

extern void *__revenant_fb_nw_parameters_create(void);
extern void *__revenant_fb_nw_privacy_context_create(const char *description);
extern void __revenant_fb_nw_privacy_context_require_encrypted_name_resolution(void *context, bool require, void *fallback);
extern void __revenant_fb_nw_parameters_set_privacy_context(void *parameters, void *context);
extern void *__revenant_fb_nw_endpoint_create_host(const char *hostname, const char *port);
extern void *__revenant_fb_nw_connection_create(void *endpoint, void *parameters);
extern void __revenant_fb_nw_connection_set_state_changed_handler(void *connection, void (^handler)(int state, void *error));
extern void __revenant_fb_nw_connection_start(void *connection);
extern void __revenant_fb_nw_connection_cancel(void *connection);
extern void __revenant_fb_nw_connection_set_queue(void *connection, dispatch_queue_t queue);
extern nw_error_domain_t __revenant_fb_nw_error_get_error_domain(void *error);
extern int __revenant_fb_nw_error_get_error_code(void *error);

enum { revenant_state_failed = 4 };

struct revenant_outcome {
    BOOL reached;
    int state;
    nw_error_domain_t domain;
    int code;
};

static struct revenant_outcome revenant_connect(BOOL requireEncrypted)
{
    void *context = __revenant_fb_nw_privacy_context_create("revenant privacy test");
    __revenant_fb_nw_privacy_context_require_encrypted_name_resolution(context, requireEncrypted, NULL);
    void *parameters = __revenant_fb_nw_parameters_create();
    __revenant_fb_nw_parameters_set_privacy_context(parameters, context);
    void *endpoint = __revenant_fb_nw_endpoint_create_host("localhost", "9");
    void *connection = __revenant_fb_nw_connection_create(endpoint, parameters);
    __revenant_fb_nw_connection_set_queue(connection, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));

    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block struct revenant_outcome outcome = {NO, -1, 0, 0};
    __revenant_fb_nw_connection_set_state_changed_handler(connection, ^(int state, void *error) {
        if (state != revenant_state_failed && state != 3 && state != 5)
            return;
        if (outcome.reached)
            return;
        outcome.reached = YES;
        outcome.state = state;
        if (error) {
            outcome.domain = __revenant_fb_nw_error_get_error_domain(error);
            outcome.code = __revenant_fb_nw_error_get_error_code(error);
        }
        dispatch_semaphore_signal(done);
    });
    __revenant_fb_nw_connection_start(connection);
    dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    __revenant_fb_nw_connection_cancel(connection);
    return outcome;
}

int main(void)
{
    @autoreleasepool {
        struct revenant_outcome encrypted = revenant_connect(YES);
        revenant_check(encrypted.reached && encrypted.state == revenant_state_failed,
                       "encrypted name resolution fails the connection", [NSString stringWithFormat:@"state %d", encrypted.state]);
        revenant_check(encrypted.domain == nw_error_domain_dns,
                       "a refused encrypted resolution reports the DNS error domain",
                       [NSString stringWithFormat:@"domain %d", (int)encrypted.domain]);

        struct revenant_outcome plain = revenant_connect(NO);
        revenant_check(plain.reached && !(plain.state == revenant_state_failed && plain.domain == nw_error_domain_dns),
                       "without the requirement the name is resolved as before",
                       [NSString stringWithFormat:@"state %d domain %d", plain.state, (int)plain.domain]);
    }
    return revenant_finish();
}
