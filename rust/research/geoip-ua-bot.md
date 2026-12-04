# Research: Client IP, GeoIP, UA & Bot Detection

Primary sources in `../umami`:
- `src/lib/ip.ts`
- `src/lib/detect.ts`
- `src/app/api/send/route.ts`

## Key Findings & Semantic Traps

1. **Client IP resolution (`src/lib/ip.ts`)**:
   - Honors `CLIENT_IP_HEADER` if set, otherwise walks `IP_ADDRESS_HEADERS` in order (`true-client-ip`, `cf-connecting-ip`, `fastly-client-ip`, `x-nf-client-connection-ip`, `do-connecting-ip`, `x-real-ip`, `x-appengine-user-ip`, `x-forwarded-for`, `forwarded`, `x-client-ip`, `x-cluster-client-ip`, `x-forwarded`).
   - Supports `TRUSTED_PROXIES` presets (`loopback`, `linklocal`, `private`) + custom CIDRs; walks `x-forwarded-for` / RFC 7239 `Forwarded` right-to-left when trusted proxies are configured, leftmost otherwise.
   - Normalizes IPv4-mapped IPv6 (`::ffff:1.2.3.4` -> `1.2.3.4`) and strips ports/brackets.

2. **Geo lookup (`src/lib/detect.ts`)**:
   - Skips localhost/private/invalid IPs.
   - Checks CDN geo headers (`cf-ipcountry`, `x-vercel-ip-country`, `cloudfront-viewer-country`, `eo-ipcountry`) unless `SKIP_LOCATION_HEADERS` is set or `payload.ip` was passed explicitly.
   - Falls back to `GEOLITE_DB_PATH` (`geo/GeoLite2-City.mmdb`) via `maxminddb` in Rust, formatting region as `<COUNTRY>-<SUBDIVISION>` when not already hyphenated.

3. **Bot check & IP/ASN ignore lists (`src/app/api/send/route.ts`, `src/lib/detect.ts`)**:
   - Unless `DISABLE_BOT_CHECK` is set, bots receive `200 {"beep":"boop"}` without DB writes.
   - `IGNORE_IP` (exact IP or CIDR) and `IGNORE_ASN` (against `GeoLite2-ASN.mmdb`) return `403`.

4. **Desktop vs Laptop heuristic (`src/lib/detect.ts:50-62`)**:
   - When UA parser detects `desktop` and `screen` width `<= 1920`, Umami classifies device as `laptop`. Wave 2 must preserve this rule.
