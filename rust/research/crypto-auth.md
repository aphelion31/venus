# Research: Cryptography, Auth, API Keys & 2FA

Primary sources in `../umami`:
- `src/lib/app-secret.ts`
- `src/lib/crypto.ts`
- `src/lib/jwt.ts`
- `src/lib/password.ts`
- `src/lib/auth.ts`
- `src/lib/api-key.ts`
- `src/lib/two-factor/{crypto,totp,backup-codes,rate-limit,replay-prevention,policy}.ts`

## Key Findings & Semantic Traps

1. **`APP_SECRET` validation (`src/lib/app-secret.ts`)**:
   - Rejects missing/whitespace-only values and the literal placeholder `"replace-me-with-a-random-string"`.
   - `secret()` returns lowercase hex SHA-512 of `APP_SECRET` (`crypto.ts:57-59`).

2. **AES-256-GCM encrypted token format (`src/lib/crypto.ts:6-47`)**:
   - `ALGORITHM = 'aes-256-gcm'`, `SALT_LENGTH = 64`, `IV_LENGTH = 16`, `TAG_LENGTH = 16`.
   - **Trap**: Rust's `aes_gcm::Aes256Gcm` defaults to a 12-byte nonce (`U12`). Umami uses `randomBytes(16)`, so Rust must use `aes_gcm::AesGcm<aes::Aes256, typenum::U16>`.
   - Key derivation: `PBKDF2-HMAC-SHA512(secret_str.as_bytes(), salt, 10_000, 32)`.
   - Wire layout (base64): `salt (64B) || iv (16B) || tag (16B) || ciphertext`.
   - Note that `aes_gcm` produces `ciphertext || tag`, so `tag` must be split and placed before `ciphertext` on encrypt, and re-appended after `ciphertext` on decrypt.

3. **JWT tokens (`src/lib/jwt.ts`)**:
   - `createToken` signs HS256 using `secret()` string bytes.
   - Umami session tokens (`{ userId, role, pwd }`), cache tokens (`{ websiteId, sessionId, visitId, iat, sessionLinkId, type: "cache" }`), and share tokens (`{ shareId, shareType, websiteId/boardId, type: "share" }`) do **not** include an `exp` claim.
   - **Trap**: `jsonwebtoken` v9 enforces `exp` presence by default. Clear `validation.required_spec_claims` and set `validation.validate_exp = false` when decoding Umami tokens (still validating `exp` manually if present).

4. **Passwords & `hasDefaultPassword` (`src/lib/password.ts`)**:
   - `SYSTEM_USER_ID = "41e2b680-648e-4b09-bcd7-3e2b10c06264"`.
   - `SYSTEM_USER_PASSWORD_HASH = "$2b$10$BUli0c.muyCW1ErNJc3jL.vFRFtFJWrT8/GcR4A.sUdCznaXiqFXa"`.
   - `hasDefaultPassword` returns true only when `user.id === SYSTEM_USER_ID && user.password === SYSTEM_USER_PASSWORD_HASH`.
   - Therefore: Venus uses Argon2id (`m=19456, t=2, p=1`) for new passwords and auto-upgrades legacy bcrypt hashes on login **except** when `stored_hash == SYSTEM_USER_PASSWORD_HASH`, so the UI keeps prompting the default admin to change password until they actually set a new one.
   - Upstream `"user".password` is `VARCHAR(60)` (bcrypt only); `migrations/0002_venus_compat.sql` widens it to `VARCHAR(255)` for Argon2id PHC strings.

5. **Token invalidation on password change (`src/lib/auth.ts:106`)**:
   - Session JWT stores `pwd = hash(user.password)` (SHA-512 hex of the DB hash). Any password change invalidates prior session tokens automatically.

6. **API keys (`src/lib/api-key.ts`)**:
   - Format `umami_<32 random chars>`, stored as `hashApiKey(key) = sha512_hex(key)` in `api_key.key_hash`.
   - Blocked prefixes for API keys: `/api/me/password`, `/api/me/api-keys`, `/api/2fa`, `/api/auth`, `/api/users`, `/api/admin`.

7. **2FA TOTP secret encryption (`src/lib/two-factor/crypto.ts`)**:
   - Unlike `lib/crypto.ts`, `two-factor/crypto.ts` uses `TWO_FACTOR_ENCRYPTION_KEY` (64 hex chars = 32 bytes), a **12-byte** IV (`randomBytes(12)`), and colon-separated hex: `ciphertextHex:ivHex:authTagHex`. Wave 1 must preserve this exact format separately from `lib/crypto.ts`.
