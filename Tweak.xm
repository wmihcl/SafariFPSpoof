//
//  SafariFPSpoof — per-profile WebKit fingerprint spoofing for MobileSafari
//  jailbreak (rootless / roothide), iOS 15+
//
//  Config: /var/mobile/Library/Preferences/com.safarifp.plist  (see README.md)
//  Only "seed" per profile is required — everything else is derived from it.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <CommonCrypto/CommonCrypto.h>

// defined in FPJS.mm
extern BOOL FPConfigEnabled(void);
extern NSString *FPSafariJSONConfig(void);
extern NSString *FPSafariJSBody(void);

static NSString *FPCurrentUA(void);

static NSString *FPInjectedSource(void) {
    NSString *json = FPSafariJSONConfig();
    NSString *body = FPSafariJSBody();
    if (!json.length || !body.length) return nil;
    return [NSString stringWithFormat:@"var __FP_CFG_JSON__ = %@;\n%@", json, body];
}

static void FPAttachToController(WKUserContentController *ctrl) {
    static const void *kAttachedKey = &kAttachedKey;
    if (!ctrl || !FPConfigEnabled()) return;
    if (objc_getAssociatedObject(ctrl, kAttachedKey)) return;
    objc_setAssociatedObject(ctrl, kAttachedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSString *src = FPInjectedSource();
    if (!src.length) return;
    WKUserScript *script = [[WKUserScript alloc] initWithSource:src
                                                  injectionTime:WKUserScriptInjectionTimeAtDocumentStart
                                               forMainFrameOnly:NO];
    [ctrl addUserScript:script];
    NSLog(@"[SafariFPSpoof] injected %lu bytes at documentStart", (unsigned long)src.length);
}

static NSString *FPCurrentUA(void) {
    NSDictionary *c = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.safarifp.plist"];
    if (!c) return nil;
    NSDictionary *profiles = c[@"profiles"];
    NSString *name = c[@"activeProfile"];
    NSDictionary *p = (name && profiles[name]) ? profiles[name] : nil;
    if (!p && [profiles isKindOfClass:[NSDictionary class]] && profiles.count) {
        NSString *k = [[profiles allKeys] sortedArrayUsingSelector:@selector(compare:)].firstObject;
        p = profiles[k];
    }
    id ua = p[@"ua"];
    return [ua isKindOfClass:[NSString class]] && [ua length] ? ua : nil;
}

static NSUUID *FPUUIDForSalt(NSString *salt) {
    NSDictionary *c = [NSDictionary dictionaryWithContentsOfFile:@"/var/mobile/Library/Preferences/com.safarifp.plist"];
    if (!c) return nil;
    id e = c[@"enabled"];
    if (e && ![e boolValue]) return nil;
    NSDictionary *profiles = c[@"profiles"];
    NSString *name = c[@"activeProfile"];
    NSDictionary *p = (name && profiles[name]) ? profiles[name] : nil;
    if (!p && [profiles isKindOfClass:[NSDictionary class]] && profiles.count) {
        NSString *k = [[profiles allKeys] sortedArrayUsingSelector:@selector(compare:)].firstObject;
        p = profiles[k];
    }
    NSString *seed = p[@"seed"];
    if (![seed isKindOfClass:[NSString class]] || seed.length == 0) return nil;

    NSData *d = [[seed stringByAppendingString:salt] dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char h[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, h);
    h[6] = (h[6] & 0x0F) | 0x40;
    h[8] = (h[8] & 0x3F) | 0x80;
    return [[NSUUID alloc] initWithUUIDBytes:h];
}

%hook WKWebViewConfiguration
- (WKUserContentController *)userContentController {
    WKUserContentController *c = %orig;
    FPAttachToController(c);
    return c;
}
- (void)setUserContentController:(WKUserContentController *)c {
    %orig;
    FPAttachToController(c);
}
%end

%hook WKWebView
- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
    id w = %orig;
    FPAttachToController(configuration.userContentController);
    NSString *ua = FPCurrentUA();
    if (ua) [w setCustomUserAgent:ua];
    return w;
}
- (void)setCustomUserAgent:(NSString *)ua {
    NSString *f = FPCurrentUA();
    %orig(f ?: ua);
}
%end

%hook UIDevice
- (NSUUID *)identifierForVendor {
    NSUUID *f = FPUUIDForSalt(@"idfv");
    return f ?: %orig;
}
%end

%hook ASIdentifierManager
- (NSUUID *)advertisingIdentifier {
    NSUUID *f = FPUUIDForSalt(@"idfa");
    return f ?: %orig;
}
- (BOOL)isAdvertisingTrackingEnabled { return YES; }
%end

%ctor {
    NSLog(@"[SafariFPSpoof] loaded, enabled=%d", (int)FPConfigEnabled());
}
