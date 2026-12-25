#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Native Wi-Fi transport added to the original P4Bluetooth app.
///
/// The original BLE `P4Link` remains the connection authority; this class only
/// adds a Wi-Fi path for `/api/*` requests while the existing BLE link is up.
/// Every method is expected to be called on the main thread and replies on the
/// main thread, just like WKScriptMessageHandlerWithReply.
@interface P4WiFiTransport : NSObject

+ (instancetype)shared;

/// Current state envelope: `{ok:true, wifi:{host,reachable,checking,error,...}}`.
- (NSDictionary *)statusEnvelope;

/// GET a cheap API endpoint and update reachability. Replies with a status
/// envelope. A concurrent probe replies immediately with the current state.
- (void)probeWithReply:(void (^)(NSDictionary *result))reply;

/// Change the device host. Valid forms: `host`, `host:port`,
/// `http://host[:port]`. Replies with the status envelope or `{ok:false,error}`.
- (void)setHost:(NSString *)rawHost reply:(void (^)(NSDictionary *result))reply;

/// Forward one `/api/*` request over HTTP. Replies with one of:
///   {ok:true, via:"wifi", data:<parsed JSON or {csv:text}>, wifi:state}
///   {ok:true, via:"ble", wifi:state}                  // transport failure
///   {ok:false, error:"...", wifi:state}               // HTTP error / bad response
/// The JS layer falls back to the original BLE tunnel only for `via:"ble"`.
- (void)fetchPath:(NSString *)path
           method:(NSString *)method
             body:(NSString *)body
            reply:(void (^)(NSDictionary *result))reply;

@end

NS_ASSUME_NONNULL_END
