//
//  FPJS.mm — config loading, seed-based profile derivation, injected JS body
//
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonCrypto.h>

static NSString *FPConfigPath(void) {
    return @"/var/mobile/Library/Preferences/com.safarifp.plist";
}

static NSDictionary *FPConfigDict(void) {
    static NSDictionary *cfg = nil;
    static NSDate *cfgDate = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *a = [[NSFileManager defaultManager] attributesOfItemAtPath:FPConfigPath() error:nil];
        cfgDate = a[NSFileModificationDate];
        cfg = [NSDictionary dictionaryWithContentsOfFile:FPConfigPath()];
    });
    return cfg;
}

BOOL FPConfigEnabled(void) {
    NSDictionary *c = FPConfigDict();
    if (!c) return NO;
    id e = c[@"enabled"];
    return e ? [e boolValue] : YES;
}

static NSData *FPSha(NSString *s) {
    NSData *d = [s dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char h[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, h);
    return [NSData dataWithBytes:h length:CC_SHA256_DIGEST_LENGTH];
}

// profile dict: only "seed" is mandatory; everything else is derived or overridden
static NSDictionary *FPResolvedProfile(void) {
    NSDictionary *c = FPConfigDict();
    if (!c) return nil;
    NSDictionary *profiles = c[@"profiles"];
    if (![profiles isKindOfClass:[NSDictionary class]] || profiles.count == 0) {
        static NSArray *geo = nil;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            geo = @[
                @{@"tz": @"Europe/Berlin",       @"off": @(-60),  @"lang": @"de-DE"},
                @{@"tz": @"Europe/London",       @"off": @(0),    @"lang": @"en-GB"},
                @{@"tz": @"America/New_York",    @"off": @(300),  @"lang": @"en-US"},
                @{@"tz": @"America/Los_Angeles", @"off": @(480),  @"lang": @"en-US"},
                @{@"tz": @"Europe/Warsaw",       @"off": @(-60),  @"lang": @"pl-PL"},
                @{@"tz": @"Europe/Paris",        @"off": @(-60),  @"lang": @"fr-FR"},
                @{@"tz": @"Europe/Madrid",       @"off": @(-60),  @"lang": @"es-ES"},
                @{@"tz": @"America/Chicago",     @"off": @(360),  @"lang": @"en-US"},
                @{@"tz": @"Europe/Amsterdam",    @"off": @(-60),  @"lang": @"nl-NL"},
                @{@"tz": @"Europe/Rome",         @"off": @(-60),  @"lang": @"it-IT"},
            ];
        });
        (void)geo;
    }
    NSString *name = c[@"activeProfile"];
    NSDictionary *p = nil;
    if (name && profiles[name]) p = profiles[name];
    if (!p) {
        NSString *k = [[profiles allKeys] sortedArrayUsingSelector:@selector(compare:)].firstObject;
        p = k ? profiles[k] : nil;
    }
    if (![p isKindOfClass:[NSDictionary class]]) return nil;

    NSString *seed = p[@"seed"];
    if (![seed isKindOfClass:[NSString class]] || seed.length == 0) seed = @"default";
    NSData *h = FPSha([seed stringByAppendingString:@":derived"]);
    const uint8_t *b = (const uint8_t *)h.bytes;

    NSArray *geo = @[
        @{@"tz": @"Europe/Berlin",       @"off": @(-60),  @"lang": @"de-DE"},
        @{@"tz": @"Europe/London",       @"off": @(0),    @"lang": @"en-GB"},
        @{@"tz": @"America/New_York",    @"off": @(300),  @"lang": @"en-US"},
        @{@"tz": @"America/Los_Angeles", @"off": @(480),  @"lang": @"en-US"},
        @{@"tz": @"Europe/Warsaw",       @"off": @(-60),  @"lang": @"pl-PL"},
        @{@"tz": @"Europe/Paris",        @"off": @(-60),  @"lang": @"fr-FR"},
        @{@"tz": @"Europe/Madrid",       @"off": @(-60),  @"lang": @"es-ES"},
        @{@"tz": @"America/Chicago",     @"off": @(360),  @"lang": @"en-US"},
        @{@"tz": @"Europe/Amsterdam",    @"off": @(-60),  @"lang": @"nl-NL"},
        @{@"tz": @"Europe/Rome",         @"off": @(-60),  @"lang": @"it-IT"},
    ];
    NSDictionary *g = geo[b[0] % geo.count];

    NSString *tz = p[@"tz"] ?: g[@"tz"];
    NSNumber *off = p[@"tzOffset"] ?: g[@"off"];
    NSString *lang = p[@"lang"] ?: g[@"lang"];
    NSNumber *hw = p[@"hardwareConcurrency"] ?: @((b[1] & 1) ? 4 : 6);
    NSString *ua = [p[@"ua"] isKindOfClass:[NSString class]] ? p[@"ua"] : nil;
    if (!ua && p[@"ios"]) {
        NSString *ios = p[@"ios"];                // e.g. 18_3_2
        NSString *saf = [ios stringByReplacingOccurrencesOfString:@"_" withString:@"."];
        if (saf.length > 6) saf = [saf substringToIndex:6];
        ua = [NSString stringWithFormat:@"Mozilla/5.0 (iPhone; CPU iPhone OS %@ like Mac OS X) "
              @"AppleWebKit/605.1.15 (KHTML, like Gecko) Version/%@ Mobile/15E148 Safari/604.1", ios, saf];
    }

    NSMutableArray *langs = [NSMutableArray arrayWithObject:lang];
    NSString *base = [[lang componentsSeparatedByString:@"-"] firstObject];
    if (base.length && ![langs containsObject:base]) [langs addObject:base];

    return @{
        @"seed":     seed,
        @"tz":       tz,
        @"tzOffset": off,
        @"lang":     lang,
        @"languages": langs,
        @"hw":       hw,
        @"ua":       ua ?: [NSNull null],
        @"glVendor":   p[@"glVendor"]   ?: @"Apple Inc.",
        @"glRenderer": p[@"glRenderer"] ?: @"Apple GPU",
    };
}

static NSString *FPCurrentUA(void) {
    NSDictionary *p = FPResolvedProfile();
    id ua = p[@"ua"];
    return ([ua isKindOfClass:[NSString class]] && [ua length]) ? ua : nil;
}

NSString *FPSafariJSONConfig(void) {
    NSDictionary *p = FPResolvedProfile();
    if (!p) return nil;
    NSMutableDictionary *c = [p mutableCopy];
    if (c[@"ua"] == [NSNull null]) [c removeObjectForKey:@"ua"];
    NSData *d = [NSJSONSerialization dataWithJSONObject:c options:0 error:nil];
    return d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : nil;
}

static const char *const kFPSafariJS = R"FPJS(
(function () {
  'use strict';
  var CFG = (typeof __FP_CFG_JSON__ !== 'undefined') ? __FP_CFG_JSON__ : null;
  if (!CFG || !CFG.seed) return;
  if (typeof window === 'undefined') return;

  function h32(s) {
    var h = 2166136261 >>> 0;
    for (var i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0; }
    return h >>> 0;
  }
  function rng(label) {
    var a = (h32(CFG.seed + ':' + label) ^ 0x9E3779B9) >>> 0;
    return function () {
      a = (a + 0x6D2B79F5) >>> 0;
      var t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }
  function def(obj, name, value) {
    try {
      Object.defineProperty(obj, name, { get: function () { return value; }, configurable: true, enumerable: true });
    } catch (e) {}
  }

  /* ---------- navigator ---------- */
  var nav = (typeof Navigator !== 'undefined') ? Navigator.prototype : null;
  if (nav) {
    def(nav, 'language', CFG.lang);
    def(nav, 'languages', CFG.languages);
    def(nav, 'hardwareConcurrency', CFG.hw);
    if (CFG.ua) {
      def(nav, 'userAgent', CFG.ua);
      def(nav, 'appVersion', String(CFG.ua).replace(/^Mozilla\//, ''));
    }
    def(nav, 'vendor', 'Apple Computer, Inc.');
    def(nav, 'vendorSub', '');
    def(nav, 'productSub', '20030107');
  }

  /* ---------- timezone (Intl + Date) ---------- */
  try {
    var OrigDTF = Intl.DateTimeFormat;
    function FPDTF(locales, options) {
      var o = {};
      if (options) { for (var k in options) o[k] = options[k]; }
      if (!o.timeZone) o.timeZone = CFG.tz;
      return new OrigDTF(locales, o);
    }
    FPDTF.prototype = OrigDTF.prototype;
    FPDTF.supportedLocalesOf = OrigDTF.supportedLocalesOf.bind(OrigDTF);
    Intl.DateTimeFormat = FPDTF;
  } catch (e) {}
  try {
    Date.prototype.getTimezoneOffset = function () { return CFG.tzOffset; };
  } catch (e) {}

  /* ---------- canvas noise ---------- */
  function noisePixels(data, label) {
    if (!data || data.length < 16) return data;
    var r = rng(label);
    var n = Math.min(80, data.length);
    for (var k = 0; k < n; k++) {
      var px = Math.floor(r() * (data.length / 4)) * 4;
      var ch = px + Math.floor(r() * 3);          /* never alpha */
      var d = (r() < 0.5) ? -1 : 1;
      var v = data[ch] + d;
      data[ch] = v < 0 ? 0 : (v > 255 ? 255 : v);
    }
    return data;
  }

  var C2D = window.CanvasRenderingContext2D && CanvasRenderingContext2D.prototype;
  var origGID = null;
  if (C2D) {
    origGID = C2D.getImageData;
    C2D.getImageData = function () {
      var out = origGID.apply(this, arguments);
      try {
        if (out && out.data) noisePixels(out.data, 'gid:' + arguments[0] + ':' + arguments[1] + ':' + arguments[2] + ':' + arguments[3]);
      } catch (e) {}
      return out;
    };
  }
  var HCE = window.HTMLCanvasElement && HTMLCanvasElement.prototype;
  if (HCE && origGID) {
    var origToDataURL = HCE.toDataURL;
    HCE.toDataURL = function () {
      try {
        var w = this.width, h = this.height;
        if (w > 0 && h > 0 && w * h <= 4096 * 4096) {
          var c = document.createElement('canvas'); c.width = w; c.height = h;
          var ctx = c.getContext('2d');
          if (ctx) {
            ctx.drawImage(this, 0, 0);
            var img = origGID.call(ctx, 0, 0, w, h);
            if (img && img.data) noisePixels(img.data, 'tdu');
            ctx.putImageData(img, 0, 0);
            return origToDataURL.apply(c, arguments);
          }
        }
      } catch (e) {}
      return origToDataURL.apply(this, arguments);
    };
  }

  /* ---------- WebGL ---------- */
  function patchGL(proto) {
    if (!proto) return;
    var gp = proto.getParameter;
    if (gp) {
      proto.getParameter = function (p) {
        if (p === 37445) return CFG.glVendor;    /* UNMASKED_VENDOR_WEBGL */
        if (p === 37446) return CFG.glRenderer;  /* UNMASKED_RENDERER_WEBGL */
        return gp.apply(this, arguments);
      };
    }
    var gse = proto.getSupportedExtensions;
    if (gse) {
      proto.getSupportedExtensions = function () {
        var e = gse.apply(this, arguments);
        try {
          if (e && e.indexOf('WEBGL_debug_renderer_info') < 0) e = e.concat(['WEBGL_debug_renderer_info']);
        } catch (_) {}
        return e;
      };
    }
    var ge = proto.getExtension;
    if (ge) {
      proto.getExtension = function (name) {
        var r = ge.apply(this, arguments);
        if (!r && name === 'WEBGL_debug_renderer_info')
          return { UNMASKED_VENDOR_WEBGL: 37445, UNMASKED_RENDERER_WEBGL: 37446 };
        return r;
      };
    }
  }
  patchGL(window.WebGLRenderingContext && WebGLRenderingContext.prototype);
  patchGL(window.WebGL2RenderingContext && WebGL2RenderingContext.prototype);

  /* ---------- audio ---------- */
  if (window.AnalyserNode) {
    var ap = AnalyserNode.prototype;
    if (ap.getFloatFrequencyData) {
      var gf = ap.getFloatFrequencyData;
      ap.getFloatFrequencyData = function (arr) {
        gf.apply(this, arguments);
        try {
          var r = rng('afd');
          for (var i = 0; i < arr.length; i++) arr[i] += (r() - 0.5) * 0.0004;
        } catch (e) {}
      };
    }
    if (ap.getByteFrequencyData) {
      var gb = ap.getByteFrequencyData;
      ap.getByteFrequencyData = function (arr) {
        gb.apply(this, arguments);
        try {
          var r = rng('abd');
          for (var i = 0; i < arr.length; i++) {
            var v = arr[i] + Math.round((r() - 0.5) * 1);
            arr[i] = v < 0 ? 0 : (v > 255 ? 255 : v);
          }
        } catch (e) {}
      };
    }
  }
  if (window.AudioBuffer) {
    var abp = AudioBuffer.prototype;
    if (abp.getChannelData) {
      var gcd = abp.getChannelData;
      abp.getChannelData = function () {
        var out = gcd.apply(this, arguments);
        try {
          var r = rng('gcd');
          for (var i = 0; i < out.length; i++) out[i] += (r() - 0.5) * 1e-7;
        } catch (e) {}
        return out;
      };
    }
  }
})();
)FPJS";

NSString *FPSafariJSBody(void) {
    return [NSString stringWithUTF8String:kFPSafariJS];
}
