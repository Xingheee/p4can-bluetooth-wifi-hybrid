#import <Foundation/Foundation.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
#import "P4WiFiTransport.h"

/// Objective-C IMP currently installed for PanelController's
/// `userContentController:didReceiveScriptMessage:replyHandler:`.
static IMP P4OriginalMessageIMP = NULL;

typedef void (^P4WiFiReplyBlock)(id _Nullable result, NSString * _Nullable error);

static NSDictionary *P4WiFiParseJSONObject(NSString *text) {
    if (![text isKindOfClass:NSString.class] || text.length == 0) return nil;
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [object isKindOfClass:NSDictionary.class] ? (NSDictionary *)object : nil;
}

/// Handle only paths the original app never knew about. Returning NO means
/// "fall through to the untouched Swift implementation of PanelController".
static BOOL P4WiFiHandleMessage(WKScriptMessage *message, P4WiFiReplyBlock reply) {
    id rawBody = message.body;
    if (![rawBody isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *body = (NSDictionary *)rawBody;
    id pathValue = body[@"path"];
    if (![pathValue isKindOfClass:NSString.class]) return NO;
    NSString *path = (NSString *)pathValue;
    if (![path hasPrefix:@"/wifi/"]) return NO;

    if ([path isEqualToString:@"/wifi/status"]) {
        reply([[P4WiFiTransport shared] statusEnvelope], nil);
        return YES;
    }
    if ([path isEqualToString:@"/wifi/probe"]) {
        [[P4WiFiTransport shared] probeWithReply:^(NSDictionary *result) {
            reply(result, nil);
        }];
        return YES;
    }
    if ([path isEqualToString:@"/wifi/set-host"]) {
        NSString *text = [body[@"body"] isKindOfClass:NSString.class] ? body[@"body"] : @"";
        NSDictionary *json = P4WiFiParseJSONObject(text);
        NSString *host = [json[@"host"] isKindOfClass:NSString.class] ? json[@"host"] : @"";
        [[P4WiFiTransport shared] setHost:host reply:^(NSDictionary *result) {
            reply(result, nil);
        }];
        return YES;
    }
    if ([path isEqualToString:@"/wifi/fetch"]) {
        NSString *text = [body[@"body"] isKindOfClass:NSString.class] ? body[@"body"] : @"";
        NSDictionary *json = P4WiFiParseJSONObject(text);
        if (!json) {
            reply(@{@"ok": @NO, @"error": @"WiFi 请求格式无效"}, nil);
            return YES;
        }
        NSString *requestPath = [json[@"path"] isKindOfClass:NSString.class] ? json[@"path"] : @"";
        NSString *method = [json[@"method"] isKindOfClass:NSString.class] ? json[@"method"] : @"GET";
        NSString *requestBody = [json[@"body"] isKindOfClass:NSString.class] ? json[@"body"] : @"";
        [[P4WiFiTransport shared] fetchPath:requestPath method:method body:requestBody
                                       reply:^(NSDictionary *result) {
            reply(result, nil);
        }];
        return YES;
    }

    reply(@{@"ok": @NO, @"error": @"不支持该 WiFi 请求"}, nil);
    return YES;
}

static void P4WiFiUserContentIMP(id self, SEL _cmd,
                                 WKUserContentController *controller,
                                 WKScriptMessage *message,
                                 id replyHandler) {
    P4WiFiReplyBlock reply = (P4WiFiReplyBlock)replyHandler;
    if (P4WiFiHandleMessage(message, reply)) return;
    if (P4OriginalMessageIMP) {
        ((void (*)(id, SEL, id, id, id))P4OriginalMessageIMP)(
            self, _cmd, controller, message, replyHandler
        );
    }
}

static Class P4WiFiFindPanelController(void) {
    const char *names[] = {
        "_TtC11P4Bluetooth15PanelController",
        "P4Bluetooth.PanelController",
    };
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
        Class cls = objc_getClass(names[i]);
        if (cls) return cls;
    }
    // Defensive fallback if a future build changes the Swift class name.
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return Nil;
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return Nil;
    count = objc_getClassList(classes, count);
    Class result = Nil;
    for (int i = 0; i < count; i++) {
        const char *name = class_getName(classes[i]);
        if (name && strstr(name, "PanelController")) {
            result = classes[i];
            break;
        }
    }
    free(classes);
    return result;
}

static BOOL P4WiFiInstallSwizzle(void) {
    if (P4OriginalMessageIMP) return YES;
    Class cls = P4WiFiFindPanelController();
    if (!cls) return NO;
    NSArray<NSString *> *selectors = @[
        @"userContentController:didReceiveScriptMessage:replyHandler:",
        @"userContentController:didReceive:replyHandler:",
    ];
    for (NSString *name in selectors) {
        Method method = class_getInstanceMethod(cls, NSSelectorFromString(name));
        if (!method) continue;
        P4OriginalMessageIMP = method_getImplementation(method);
        method_setImplementation(method, (IMP)P4WiFiUserContentIMP);
        NSLog(@"[P4WiFiBridge] installed on %@ (%@)", NSStringFromClass(cls), name);
        return YES;
    }
    return NO;
}

static void P4WiFiRetryInstall(int attempt);

static void P4WiFiScheduleRetry(int attempt) {
    if (attempt > 100) {
        NSLog(@"[P4WiFiBridge] PanelController not found; Wi-Fi bridge disabled");
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        P4WiFiRetryInstall(attempt);
    });
}

static void P4WiFiRetryInstall(int attempt) {
    if (P4WiFiInstallSwizzle()) return;
    P4WiFiScheduleRetry(attempt + 1);
}

__attribute__((constructor)) static void P4WiFiBridgeConstructor(void) {
    if (!P4WiFiInstallSwizzle()) {
        P4WiFiScheduleRetry(1);
    }
}
