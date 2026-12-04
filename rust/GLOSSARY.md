# Glossary (`umami` -> `venus`)

Shared domain terms, database names, and Rust identifiers across all waves.

| Umami term / symbol | Meaning | PostgreSQL table / column | Venus Rust name |
| --- | --- | --- | --- |
| `User` | Account owner, admin, or view-only user (`admin`, `user`, `view-only`) | `"user"` (`user_id`, `username`, `password`, `role`) | `UserRecord`, `Role` |
| `SYSTEM_USER_ID` | Built-in initial admin UUID (`41e2b680-648e-4b09-bcd7-3e2b10c06264`) | `"user"."user_id"` | `crypto::SYSTEM_USER_ID` |
| `ApiKey` | Bearer `umami_<32chars>` key stored as SHA-512 hex (`key_hash`) | `"api_key"` | `ApiKeyAuth` |
| `Team` / `TeamUser` | Multi-user workspace (`team-owner`, `team-manager`, `team-member`, `team-view-only`) | `"team"`, `"team_user"` | `TeamRole` |
| `Website` | Tracked property (`website_id`, `domain`, `share_id` moved to `share`, `recorder_enabled`) | `"website"` | `Website` |
| `Session` | Deterministic UUIDv5 visitor session (browser, OS, device, screen, language, geo, `distinct_id`) | `"session"` | `Session` |
| `SessionLink` | Maps `(website_id, distinct_id, session_id)` on `identify` calls | `"session_link"` | `SessionLink` |
| `WebsiteEvent` | Pageview (`1`), custom event (`2`), link (`3`), pixel (`4`), performance (`5`) | `"website_event"` | `EventType`, `WebsiteEvent` |
| `EventData` / `SessionData` | Typed dynamic key-value attributes (`1=string`, `2=number`, `3=boolean`, `4=date`, `5=array`) | `"event_data"`, `"session_data"` | `DataType` |
| `Share` | Public read-only token entity (`1=website`, `2=link`, `3=pixel`, `4=board`) | `"share"` | `EntityType`, `ShareToken` |
| `Board` / `Report` / `Segment` | Saved dashboards, report queries (`funnel`, `retention`, `utm`, ...), and audience filters | `"board"`, `"report"`, `"segment"` | `Board`, `Report`, `Segment` |
| `Link` / `Pixel` | Short redirect (`/q/:slug`) and tracking pixel (`/p/:slug`) entities | `"link"`, `"pixel"` | `Link`, `Pixel` |
| `ErrorIssue` / `ErrorEvent` | Grouped frontend JS error issues & occurrences (`error_rate_limit`) | `"error_issue"`, `"error_event"` | `ErrorIssue`, `ErrorEvent` |
| `SessionReplay` / `HeatmapEvent` | Chunked rrweb recordings (`Bytes`) and click/scroll heatmap coordinates | `"session_replay"`, `"heatmap_event"` | `SessionReplay`, `HeatmapEvent` |
| `secret()` | SHA-512 hex digest of `APP_SECRET` | — | `crypto::derive_secret` |
| `createSecureToken` | AES-256-GCM (`64B` salt + `16B` IV + `16B` tag) over HS256 JWT | — | `crypto::create_secure_token` |
