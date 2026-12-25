#import <Foundation/Foundation.h>
#import "P4WiFiTransport.h"

static void waitForResult(void (^start)(void (^done)(NSDictionary *result)), NSDictionary * __strong *out) {
    __block BOOL finished = NO;
    __block NSDictionary *captured = nil;
    start(^(NSDictionary *result) {
        captured = result;
        finished = YES;
    });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:8.0];
    while (!finished && [[NSDate date] compare:deadline] == NSOrderedAscending) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
    if (!finished) {
        fputs("FAIL: timed out waiting for reply\n", stderr);
        exit(1);
    }
    *out = captured;
}

static void expect(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
        exit(1);
    }
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        P4WiFiTransport *transport = [P4WiFiTransport shared];
        NSDictionary *result = nil;

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport setHost:@"127.0.0.1:8080" reply:done];
        }, &result);
        expect([result[@"ok"] boolValue], @"set host succeeds");
        expect([result[@"wifi"][@"host"] isEqual:@"127.0.0.1:8080"], @"host is normalized/stored");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport probeWithReply:done];
        }, &result);
        expect([result[@"ok"] boolValue], @"probe envelope ok");
        expect([result[@"wifi"][@"reachable"] boolValue], @"mock probe reachable");
        expect([result[@"wifi"][@"error"] isEqual:@""], @"no probe error");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport fetchPath:@"/api/profile/status" method:@"GET" body:@"" reply:done];
        }, &result);
        expect([result[@"ok"] boolValue], @"fetch ok");
        expect([result[@"via"] isEqual:@"wifi"], @"probe enables WiFi fetch");
        expect([result[@"data"] isKindOfClass:NSDictionary.class], @"fetch data is JSON object");
        expect(result[@"data"][@"profileName"] != nil, @"fetch data has profileName");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport fetchPath:@"/api/profile/status" method:@"POST" body:@"not-json" reply:done];
        }, &result);
        expect(result[@"via"] != nil || [result[@"ok"] boolValue] == NO, @"POST returns envelope");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport setHost:@"127.0.0.1:65534" reply:done];
        }, &result);
        expect([result[@"ok"] boolValue], @"set unreachable host succeeds");
        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport probeWithReply:done];
        }, &result);
        expect(![result[@"wifi"][@"reachable"] boolValue], @"unreachable host marks probe offline");
        expect([result[@"wifi"][@"error"] length] > 0, @"offline probe has error");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport fetchPath:@"/api/profile/status" method:@"GET" body:@"" reply:done];
        }, &result);
        expect([result[@"ok"] boolValue] && [result[@"via"] isEqual:@"ble"], @"offline fetch requests BLE fallback");
        expect(result[@"data"] == nil, @"BLE fallback carries no WiFi data");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport setHost:@"http://bad host/" reply:done];
        }, &result);
        expect(![result[@"ok"] boolValue], @"invalid host is rejected");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport setHost:@"192.168.4.1" reply:done];
        }, &result);
        expect([result[@"ok"] boolValue], @"default-like host restored");
        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport fetchPath:@"/api/profile/status" method:@"PATCH" body:@"" reply:done];
        }, &result);
        expect(![result[@"ok"] boolValue], @"unsupported HTTP method is rejected");

        waitForResult(^(void (^done)(NSDictionary *)) {
            [transport fetchPath:@"/not-api" method:@"GET" body:@"" reply:done];
        }, &result);
        expect(![result[@"ok"] boolValue], @"non-/api path is rejected");

        puts("P4WiFiTransportSmoke: all assertions passed");
    }
    return 0;
}
