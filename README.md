# SafariFPSpoof

Per-profile **WebKit fingerprint spoofing for MobileSafari** (jailbreak, rootless + roothide, iOS 15+).

Injected into `com.apple.mobilesafari` (MobileSubstrate / ElleKit filter). For every profile
(defined by a `seed`) it injects a `WKUserScript` at `documentStart` (all frames) that makes
canvas / WebGL / audio / navigator / timezone / languages deterministic per profile:

- `canvas`: `getImageData` + `toDataURL` (pixel-level deterministic noise)
- `WebGL`/`WebGL2`: `UNMASKED_VENDOR_WEBGL` / `UNMASKED_RENDERER_WEBGL`, `getSupportedExtensions`
- `AudioContext`: `AnalyserNode.getFloatFrequencyData` / `getByteFrequencyData`, `AudioBuffer.getChannelData`
- `navigator`: `language`, `languages`, `hardwareConcurrency`, `userAgent`/`appVersion` (optional `ua`)
- `Intl.DateTimeFormat` + `Date.prototype.getTimezoneOffset` (per-profile timezone)
- optionally a custom User-Agent (`ua` or `ios` key)
- `UIDevice.identifierForVendor` / `ASIdentifierManager.advertisingIdentifier` per profile

## Config

`/var/mobile/Library/Preferences/com.safarifp.plist` — reloaded on next Safari launch (no respring):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>enabled</key><true/>
  <key>activeProfile</key><string>alpha</string>
  <key>profiles</key>
  <dict>
    <key>alpha</key>
    <dict>
      <key>seed</key><string>alpha-1</string>
      <!-- optional overrides -->
      <key>tz</key><string>Europe/Berlin</string>
      <key>tzOffset</key><integer>-60</integer>
      <key>lang</key><string>de-DE</string>
      <key>hardwareConcurrency</key><integer>6</integer>
    </dict>
    <key>bravo</key>
    <dict>
      <key>seed</key><string>bravo-7</string>
      <key>tz</key><string>America/New_York</string>
      <key>tzOffset</key><integer>300</integer>
      <key>lang</key><string>en-US</string>
    </dict>
  </dict>
</dict>
</plist>
```

Only `seed` is required: timezone, language, hardware concurrency, GL vendor/renderer are derived
from the seed (SHA-256). Switch `activeProfile` and relaunch Safari to get a different identity.

## Install

```sh
dpkg -i com.wmihcl.safarifpspoof_*_iphoneos-arm64.deb     # rootless  (/var/jb)
dpkg -i com.wmihcl.safarifpspoof_*_iphoneos-arm64e.deb    # roothide  (/Library)
killall -9 MobileSafari
```

## Notes / limits

- Screen size and `devicePixelRatio` stay the real device values (keeps `window.innerWidth` in sync).
- Cookie/localStorage isolation between profiles is **not** done yet (all profiles share Safari storage).
- Works only in Safari (hooks `WKWebView`); other apps' WKWebViews are unaffected.
