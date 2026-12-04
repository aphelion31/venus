# Research: Schema, Migrations, Filters & SQL Queries

Primary sources in `../umami`:
- `prisma/schema.prisma`
- `prisma/migrations/01_init/migration.sql` .. `27_add_error_tracking/migration.sql`
- `src/lib/constants.ts`
- `src/lib/prisma.ts`

## Key Findings & Semantic Traps

1. **Migrations (`prisma/migrations/`)**:
   - 27 numbered SQL migrations (`01_init` through `27_add_error_tracking`) define 30 tables across 22 Prisma models + `team_website` and indexes.
   - `01_init` requires `CREATE EXTENSION IF NOT EXISTS "pgcrypto";` and seeds `SYSTEM_USER_ID` (`admin` / `umami`).
   - `migrations/0001_schema.sql` is generated via `pg_dump --schema-only` after applying all 27 Umami migrations in order so every table, constraint, column type, and index matches Umami v3.5.1 identically.

2. **Query parameter & filter column whitelist (`src/lib/constants.ts:86-111`)**:
   - `FILTER_COLUMNS` maps external API filter keys (`path`, `referrer`, `domain`, `hostname`, `distinctId`, `title`, `query`, `os`, `browser`, `device`, `country`, `region`, `city`, `language`, `event`, `tag`, `eventType`, `utmSource`, `utmMedium`, `utmCampaign`, `utmContent`, `utmTerm`) to exact PostgreSQL column names.
   - `OPERATORS`: `eq`, `neq`, `s`, `ns`, `c`, `dnc`, `re`, `nre`, `t`, `f`, `gt`, `lt`, `gte`, `lte`, `bf`, `after` (`af`).

3. **Typed EAV tables (`event_data`, `session_data`)**:
   - `DATA_TYPE`: `1=string`, `2=number`, `3=boolean`, `4=date`, `5=array`.
   - `number_value` and CWV metrics (`lcp`, `inp`, `cls`, `fcp`, `ttfb`, `revenue`) use PostgreSQL `DECIMAL` (`rust_decimal` or `f64` cast in SQL as needed).

4. **Column width constraints (`FIELD_LENGTH`)**:
   - `browser/os/device`: 20 chars; `screen`: 11; `language`: 35; `country`: `CHAR(2)`; `region`: 20; `city/distinctId/eventName/tag`: 50; `hostname`: 100; `urlPath/urlQuery/referrer*/pageTitle/dataKey/stringValue`: 500.
   - Ingestion in Wave 2 must truncate strings cleanly before `INSERT` to match Umami's `truncateString` behavior.
