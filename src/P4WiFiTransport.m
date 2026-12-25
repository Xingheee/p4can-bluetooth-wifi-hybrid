#import "P4WiFiTransport.h"

static NSString * const P4WiFiHostDefaultsKey = @"p4wifi.host";
static NSString * const P4WiFiDefaultHost = @"192.168.4.1";

@interface P4WiFiTransport ()
@property (nonatomic, copy) NSString *host;
@property (nonatomic, assign) BOOL reachable;
@property (nonatomic, assign) BOOL checking;
@property (nonatomic, assign) BOOL probeInFlight;
@property (nonatomic, copy) NSString *errorMessage;
@property (nonatomic, assign) NSTimeInterval lastCheck;
@property (nonatomic, assign) NSTimeInterval lastSuccess;
@property (nonatomic, strong) NSURLSession *session;
@end

@implementation P4WiFiTransport

+ (instancetype)shared {
    static P4WiFiTransport *shared;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ shared = [[self alloc] init]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;

    NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:P4WiFiHostDefaultsKey];
    NSString *normalized = [self normalizeHost:saved];
    _host = normalized ?: P4WiFiDefaultHost;
    _errorMessage = @"";

    NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
    config.timeoutIntervalForRequest = 3.0;
    config.timeoutIntervalForResource = 8.0;
    config.waitsForConnectivity = NO;
    config.allowsCellularAccess = NO;
    config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
    config.HTTPShouldSetCookies = YES;
    config.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyAlways;
    config.HTTPCookieStorage = [NSHTTPCookieStorage sharedHTTPCookieStorage];
    config.URLCache = nil;
    _session = [NSURLSession sessionWithConfiguration:config delegate:nil delegateQueue:nil];
    return self;
}

#pragma mark - State

- (NSDictionary *)stateDictionary {
    return @{
        @"host": self.host ?: @"",
        @"reachable": @(self.reachable),
        @"checking": @(self.checking),
        @"error": self.errorMessage ?: @"",
        @"lastCheck": @((long long)llround(self.lastCheck * 1000.0)),
        @"lastSuccess": @((long long)llround(self.lastSuccess * 1000.0)),
    };
}

- (NSDictionary *)statusEnvelope {
    return @{ @"ok": @YES, @"wifi": [self stateDictionary] };
}

- (NSDictionary *)bleFallbackEnvelope {
    return @{ @"ok": @YES, @"via": @"ble", @"wifi": [self stateDictionary] };
}

- (NSDictionary *)errorEnvelope:(NSString *)message {
    return @{ @"ok": @NO, @"error": message ?: @"WiFi 请求失败", @"wifi": [self stateDictionary] };
}

#pragma mark - Host

- (nullable NSString *)normalizeHost:(nullable NSString *)raw {
    if (![raw isKindOfClass:NSString.class]) return nil;
    NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (s.length == 0 || s.length > 255) return nil;
    NSString *lower = s.lowercaseString;
    if ([lower hasPrefix:@"https://"]) {
        // The P4-CAN hotspot API is HTTP-only. Rejecting https avoids a
        // misleading "connected" state for a TLS endpoint that cannot exist.
        return nil;
    }
    if (![lower hasPrefix:@"http://"]) s = [@"http://" stringByAppendingString:s];
    NSURLComponents *components = [NSURLComponents componentsWithString:s];
    if (!components) return nil;
    if (![components.scheme.lowercaseString isEqualToString:@"http"]) return nil;
    if (components.user || components.password) return nil;
    if (components.path.length > 1 && ![components.path isEqualToString:@"/"]) return nil;
    if (components.query || components.fragment) return nil;
    NSString *host = components.host;
    NSNumber *port = components.port;
    if (host.length == 0) return nil;
    if (port && (port.intValue < 1 || port.intValue > 65535)) return nil;
    return port ? [NSString stringWithFormat:@"%@:%@", host, port] : host;
}

- (void)clearDeviceCookies {
    NSHTTPCookieStorage *storage = [NSHTTPCookieStorage sharedHTTPCookieStorage];
    for (NSHTTPCookie *cookie in storage.cookies.copy) {
        [storage deleteCookie:cookie];
    }
}

- (void)setHost:(NSString *)rawHost reply:(void (^)(NSDictionary *result))reply {
    NSString *normalized = [self normalizeHost:rawHost];
    if (!normalized) {
        reply(@{
            @"ok": @NO,
            @"error": @"WiFi 地址格式无效（示例：192.168.4.1 或 192.168.4.1:8080）",
            @"wifi": [self stateDictionary],
        });
        return;
    }
    if (![normalized isEqualToString:self.host]) {
        self.host = normalized;
        [[NSUserDefaults standardUserDefaults] setObject:normalized forKey:P4WiFiHostDefaultsKey];
        [self clearDeviceCookies];
        self.reachable = NO;
        self.checking = NO;
        self.probeInFlight = NO;
        self.errorMessage = @"";
        self.lastCheck = 0;
        self.lastSuccess = 0;
    }
    reply([self statusEnvelope]);
}

#pragma mark - Probe

- (NSString *)friendlyError:(NSError *)error {
    switch (error.code) {
        case NSURLErrorTimedOut: return @"连接超时";
        case NSURLErrorCannotConnectToHost: return @"无法连接";
        case NSURLErrorNotConnectedToInternet: return @"iPhone 未连接 Wi-Fi";
        case NSURLErrorNetworkConnectionLost: return @"网络已断开";
        case NSURLErrorCannotFindHost: return @"找不到主机";
        case NSURLErrorUnsupportedURL: return @"WiFi 地址无效";
        default: return error.localizedDescription ?: @"网络错误";
    }
}

- (void)probeWithReply:(void (^)(NSDictionary *result))reply {
    if (self.probeInFlight) {
        reply([self statusEnvelope]);
        return;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    long long ms = llround(now * 1000.0);
    NSString *urlString = [NSString stringWithFormat:@"http://%@/api/profile/status?probe=%lld", self.host, ms];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        self.reachable = NO;
        self.errorMessage = @"WiFi 地址无效";
        reply([self statusEnvelope]);
        return;
    }

    self.probeInFlight = YES;
    self.checking = YES;
    self.errorMessage = @"";

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                          cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                      timeoutInterval:3.0];
    request.HTTPMethod = @"GET";
    [request setValue:@"no-cache" forHTTPHeaderField:@"Cache-Control"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];

    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.probeInFlight = NO;
            self.checking = NO;
            self.lastCheck = [NSDate timeIntervalSinceReferenceDate];
            if (error) {
                self.reachable = NO;
                self.errorMessage = [self friendlyError:error];
            } else if ([response isKindOfClass:NSHTTPURLResponse.class]) {
                self.reachable = YES;
                self.errorMessage = @"";
                self.lastSuccess = self.lastCheck;
            } else {
                self.reachable = NO;
                self.errorMessage = @"无响应";
            }
            reply([self statusEnvelope]);
        });
    }];
    [task resume];
}

#pragma mark - API fetch

- (void)fetchPath:(NSString *)path
           method:(NSString *)method
             body:(NSString *)body
            reply:(void (^)(NSDictionary *result))reply {
    if (![path isKindOfClass:NSString.class] || ![path hasPrefix:@"/api/"]
        || path.length > 8192) {
        reply([self errorEnvelope:@"WiFi 请求路径无效"]);
        return;
    }
    if (![method isKindOfClass:NSString.class]
        || !([method isEqualToString:@"GET"] || [method isEqualToString:@"POST"])) {
        reply([self errorEnvelope:@"不支持的 HTTP 方法"]);
        return;
    }
    NSCharacterSet *illegal = [NSCharacterSet characterSetWithCharactersInString:@"\r\n\t "];
    if ([path rangeOfCharacterFromSet:illegal].location != NSNotFound) {
        reply([self errorEnvelope:@"WiFi 请求路径无效"]);
        return;
    }
    if (!self.reachable) {
        reply([self bleFallbackEnvelope]);
        return;
    }

    NSString *urlString = [NSString stringWithFormat:@"http://%@%@", self.host, path];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        reply([self errorEnvelope:@"WiFi 地址无效"]);
        return;
    }
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url
                                                          cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                      timeoutInterval:3.0];
    request.HTTPMethod = method;
    [request setValue:@"no-cache" forHTTPHeaderField:@"Cache-Control"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (body.length > 0) {
        request.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    }

    NSURLSessionDataTask *task = [self.session dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class]
                ? (NSHTTPURLResponse *)response : nil;
            if (error) {
                self.reachable = NO;
                self.errorMessage = [self friendlyError:error];
                reply([self bleFallbackEnvelope]);
                return;
            }
            if (!http) {
                self.reachable = NO;
                self.errorMessage = @"无响应";
                reply([self bleFallbackEnvelope]);
                return;
            }

            self.reachable = YES;
            self.errorMessage = @"";
            self.lastSuccess = [NSDate timeIntervalSinceReferenceDate];
            NSInteger code = http.statusCode;
            if (code < 200 || code > 299) {
                NSString *message = nil;
                if (data.length > 0) {
                    id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                    if ([object isKindOfClass:NSDictionary.class]) {
                        id value = ((NSDictionary *)object)[@"error"];
                        if ([value isKindOfClass:NSString.class] && [value length] > 0) {
                            message = value;
                        }
                    }
                }
                if (message.length == 0) {
                    message = [NSString stringWithFormat:@"固件返回 HTTP %ld", (long)code];
                }
                reply(@{@"ok": @NO, @"error": message, @"wifi": [self stateDictionary]});
                return;
            }

            // The original page's capture handler (bridgeGet + .csv) consumes
            // one non-JSON response through the BLE tunnel; mirror its {csv:…}.
            if ([path hasPrefix:@"/api/system/boot-capture.csv"]) {
                NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
                reply(@{@"ok": @YES, @"via": @"wifi", @"data": @{@"csv": text},
                        @"wifi": [self stateDictionary]});
                return;
            }
            if (data.length == 0) {
                reply(@{@"ok": @YES, @"via": @"wifi", @"data": @{},
                        @"wifi": [self stateDictionary]});
                return;
            }
            id object = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([object isKindOfClass:NSDictionary.class]) {
                reply(@{@"ok": @YES, @"via": @"wifi", @"data": object,
                        @"wifi": [self stateDictionary]});
            } else {
                reply(@{@"ok": @NO, @"error": @"WiFi 响应不是 JSON",
                        @"wifi": [self stateDictionary]});
            }
        });
    }];
    [task resume];
}

@end
