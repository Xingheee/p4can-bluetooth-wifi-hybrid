#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>

static BOOL gOriginalWasCalled = NO;

__attribute__((objc_runtime_name("_TtC11P4Bluetooth15PanelController")))
@interface TestPanelController : NSObject
@end

@implementation TestPanelController
- (void)userContentController:(WKUserContentController *)userContentController
        didReceiveScriptMessage:(WKScriptMessage *)message
                replyHandler:(void (^)(id _Nullable, NSString * _Nullable))replyHandler {
    gOriginalWasCalled = YES;
    replyHandler(@{@"original": @YES}, nil);
}
@end

@interface FakeMessage : NSObject
@property (nonatomic, strong) id body;
@end
@implementation FakeMessage
@end

static void expect(BOOL condition, NSString *message) {
    if (!condition) { fprintf(stderr, "FAIL: %s\n", message.UTF8String); exit(1); }
}

int main(void) {
    @autoreleasepool {
        TestPanelController *controller = [TestPanelController new];
        WKUserContentController *ucc = [WKUserContentController new];

        FakeMessage *message = [FakeMessage new];
        message.body = @{@"path": @"/wifi/status", @"method": @"GET", @"body": @""};
        __block NSDictionary *wifiReply = nil;
        __block BOOL called = NO;
        [controller userContentController:ucc
                  didReceiveScriptMessage:(WKScriptMessage *)message
                              replyHandler:^(id result, NSString *error) {
            wifiReply = (NSDictionary *)result;
            called = YES;
        }];
        expect(called, @"wifi status reply was not invoked");
        expect([wifiReply[@"ok"] boolValue], @"wifi status ok");
        expect([wifiReply[@"wifi"][@"host"] isKindOfClass:NSString.class], @"wifi status has host");
        expect(!gOriginalWasCalled, @"wifi path should not reach original handler");

        message.body = @{@"path": @"/api/check", @"method": @"GET", @"body": @""};
        called = NO;
        gOriginalWasCalled = NO;
        [controller userContentController:ucc
                  didReceiveScriptMessage:(WKScriptMessage *)message
                              replyHandler:^(id result, NSString *error) {
            called = YES;
        }];
        expect(gOriginalWasCalled, @"non-wifi path did not reach original handler");
        expect(called, @"original handler reply missing");

        puts("P4WiFiInjectorSmoke: all assertions passed");
    }
    return 0;
}
