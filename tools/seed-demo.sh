#!/usr/bin/env bash
# Seed realistic 30-day multi-website demo data for Venus screenshots, video, and benchmarks.
# Requires DATABASE_URL set and `venus migrate && venus seed admin ...` already executed.
set -euo pipefail

DATABASE_URL=${DATABASE_URL:?DATABASE_URL must be set}

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE
  v_admin_id uuid;
  v_site_cloud uuid := '11111111-1111-4111-8111-111111111101';
  v_site_docs  uuid := '11111111-1111-4111-8111-111111111102';
  v_site_shop  uuid := '11111111-1111-4111-8111-111111111103';
  v_link_1     uuid := '22222222-2222-4222-8222-222222222201';
  v_link_2     uuid := '22222222-2222-4222-8222-222222222202';
  v_pixel_1    uuid := '33333333-3333-4333-8333-333333333301';
  v_board_1    uuid := '44444444-4444-4444-8444-444444444401';
  v_funnel_1   uuid := '55555555-5555-4555-8555-555555555501';
  v_funnel_2   uuid := '55555555-5555-4555-8555-555555555502';
  v_goal_1     uuid := '66666666-6666-4666-8666-666666666601';
  v_goal_2     uuid := '66666666-6666-4666-8666-666666666602';
  v_issue_1    uuid := '77777777-7777-4777-8777-777777777701';
  v_issue_2    uuid := '77777777-7777-4777-8777-777777777702';
  v_issue_3    uuid := '77777777-7777-4777-8777-777777777703';
  v_countries  text[] := ARRAY['US','GB','DE','ID','JP','SG','FR','CA','NL','AU'];
  v_browsers   text[] := ARRAY['chrome','chrome','safari','firefox','edge'];
  v_os         text[] := ARRAY['Mac OS','iOS','Windows 10','Android OS','Linux'];
  v_devices    text[] := ARRAY['desktop','desktop','mobile','desktop','tablet'];
  v_paths      text[] := ARRAY['/','/pricing','/docs/getting-started','/docs/api','/features','/blog/rust-analytics','/changelog','/checkout'];
  v_refs       text[] := ARRAY['github.com','news.ycombinator.com','google.com','x.com','','reddit.com','producthunt.com'];
  v_utm_src    text[] := ARRAY['github','hn','newsletter','google','twitter',NULL];
  v_sid        uuid;
  v_vid        uuid;
  v_evid       uuid;
  v_comp_sid   uuid;
  v_comp_site  uuid;
  v_ts         timestamptz;
  v_country    text;
  v_browser    text;
  v_path       text;
  v_ref        text;
  v_utm        text;
  i            int;
  step         int;
BEGIN
  SELECT user_id INTO v_admin_id FROM "user" WHERE deleted_at IS NULL ORDER BY created_at LIMIT 1;

  -- Remove prior demo data cleanly
  DELETE FROM revenue WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM heatmap_event WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM session_replay WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM error_event WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM error_issue WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM event_data WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM website_event WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM session WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM report WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM board WHERE board_id = v_board_1;
  DELETE FROM share WHERE entity_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM website WHERE website_id IN (v_site_cloud, v_site_docs, v_site_shop);
  DELETE FROM link WHERE link_id IN (v_link_1, v_link_2);
  DELETE FROM pixel WHERE pixel_id = v_pixel_1;

  INSERT INTO website (website_id, name, domain, user_id, created_by, recorder_enabled, replay_config, created_at)
  VALUES
    (v_site_cloud, 'Venus Cloud', 'venus.analytics', v_admin_id, v_admin_id, true, '{"replayEnabled":true,"heatmapEnabled":true,"sampleRate":1.0}'::jsonb, now() - interval '60 days'),
    (v_site_docs,  'Venus Docs',  'docs.venus.dev',  v_admin_id, v_admin_id, false, NULL, now() - interval '60 days'),
    (v_site_shop,  'Aphelion Store', 'shop.aphelion.io', v_admin_id, v_admin_id, true, '{"replayEnabled":true,"heatmapEnabled":true}'::jsonb, now() - interval '60 days');

  INSERT INTO share (share_id, entity_id, share_type, name, slug, parameters, created_at)
  VALUES (gen_random_uuid(), v_site_cloud, 1, 'Venus Cloud Public', 'venus-live', '{"overview":true,"events":true}'::jsonb, now());

  -- Populate 1,200 sessions across last 58 days (growth in recent 30d vs prior period)
  FOR i IN 1..1200 LOOP
    v_sid := gen_random_uuid();
    v_vid := gen_random_uuid();
    IF i <= 380 THEN
      -- Prior 30d period (days 31..58)
      v_ts := now() - ((31 + (i % 27)) || ' days')::interval - ((i * 37 % 1440) || ' minutes')::interval;
    ELSIF i <= 1110 THEN
      -- Current 30d window with natural upward growth slope (days 1..29)
      v_ts := now() - ((1 + (sqrt((1111 - i)::float / 730.0) * 28.0)::int) || ' days')::interval - ((i * 53 % 1440) || ' minutes')::interval;
    ELSE
      -- Last 4 minutes (live active) + last 28 minutes (Realtime activity, today)
      IF i > 1185 THEN
        v_ts := now() - ((i % 4) || ' minutes')::interval;
      ELSE
        v_ts := now() - (((i % 27) + 1) || ' minutes')::interval;
      END IF;
    END IF;

    v_country := v_countries[1 + ((i * 3) % array_length(v_countries, 1))];
    v_browser := v_browsers[1 + (i % array_length(v_browsers, 1))];
    v_ref := v_refs[1 + (i % array_length(v_refs, 1))];
    v_utm := v_utm_src[1 + (i % array_length(v_utm_src, 1))];

    INSERT INTO session (session_id, website_id, browser, os, device, screen, language, country, region, city, created_at)
    VALUES (
      v_sid, v_site_cloud, v_browser,
      v_os[1 + (i % array_length(v_os, 1))],
      v_devices[1 + (i % array_length(v_devices, 1))],
      '1440x900', 'en-US', v_country,
      CASE v_country WHEN 'US' THEN 'CA' WHEN 'GB' THEN 'ENG' WHEN 'DE' THEN 'BE' WHEN 'ID' THEN 'JK' ELSE '01' END,
      CASE v_country WHEN 'US' THEN 'San Francisco' WHEN 'GB' THEN 'London' WHEN 'DE' THEN 'Berlin' WHEN 'ID' THEN 'Jakarta' WHEN 'JP' THEN 'Tokyo' ELSE 'Singapore' END,
      v_ts
    );

    -- 1 to 4 pageviews per session
    FOR step IN 0..(i % 4) LOOP
      v_evid := gen_random_uuid();
      v_path := CASE step
        WHEN 0 THEN '/'
        WHEN 1 THEN CASE WHEN i % 3 = 0 THEN '/pricing' ELSE v_paths[1 + ((i + step) % array_length(v_paths, 1))] END
        WHEN 2 THEN CASE WHEN i % 4 = 0 THEN '/checkout' ELSE '/docs/getting-started' END
        ELSE '/docs/api'
      END;
      INSERT INTO website_event (
        event_id, website_id, session_id, visit_id, created_at,
        url_path, url_query, referrer_path, referrer_domain, page_title,
        event_type, hostname, utm_source, utm_medium, utm_campaign
      ) VALUES (
        v_evid, v_site_cloud, v_sid, v_vid, v_ts + (step * 42 || ' seconds')::interval,
        v_path,
        CASE WHEN step = 0 AND v_utm IS NOT NULL THEN 'utm_source=' || v_utm ELSE NULL END,
        CASE WHEN step = 0 AND v_ref <> '' THEN '/' ELSE NULL END,
        CASE WHEN step = 0 AND v_ref <> '' THEN v_ref ELSE NULL END,
        'Venus Cloud • ' || v_path, 1, 'venus.analytics',
        CASE WHEN step = 0 THEN v_utm ELSE NULL END,
        CASE WHEN step = 0 AND v_utm IS NOT NULL THEN 'social' ELSE NULL END,
        CASE WHEN step = 0 AND v_utm IS NOT NULL THEN 'v1-launch' ELSE NULL END
      );

      -- Core Web Vitals on realistic mix of paths
      IF (step = 0 OR step = 1) AND i % 3 = 0 AND i > 380 THEN
        INSERT INTO website_event (
          event_id, website_id, session_id, visit_id, created_at,
          url_path, event_type, hostname, lcp, inp, cls, fcp, ttfb
        ) VALUES (
          gen_random_uuid(), v_site_cloud, v_sid, v_vid, v_ts + interval '2 seconds',
          v_path, 5, 'venus.analytics',
          950 + (i % 900) + step * 240, 38 + (i % 85) + step * 15, round((0.01 + ((i + step) % 7) * 0.01)::numeric, 3),
          520 + (i % 420) + step * 110, 65 + (i % 110) + step * 25
        );
      END IF;
    END LOOP;

    -- Custom conversion events + revenue
    IF i % 5 = 0 AND i > 380 THEN
      INSERT INTO website_event (
        event_id, website_id, session_id, visit_id, created_at,
        url_path, event_type, event_name, hostname
      ) VALUES (
        gen_random_uuid(), v_site_cloud, v_sid, v_vid, v_ts + interval '95 seconds',
        '/pricing', 2, CASE WHEN i % 10 = 0 THEN 'checkout' ELSE 'signup' END, 'venus.analytics'
      );
      IF i % 10 = 0 THEN
        v_evid := gen_random_uuid();
        INSERT INTO website_event (
          event_id, website_id, session_id, visit_id, created_at,
          url_path, event_type, event_name, hostname
        ) VALUES (
          v_evid, v_site_cloud, v_sid, v_vid, v_ts + interval '115 seconds',
          '/checkout', 2, 'checkout', 'venus.analytics'
        );
        INSERT INTO revenue (revenue_id, website_id, session_id, event_id, event_name, currency, revenue, created_at)
        VALUES (gen_random_uuid(), v_site_cloud, v_sid, v_evid, 'checkout', 'USD', (ARRAY[29, 79, 199])[1 + (i % 3)], v_ts + interval '115 seconds');
      END IF;
    END IF;

    -- Populate companion sites in recent 25d window so Dashboard portfolio looks complete
    IF i <= 320 THEN
      v_comp_sid := gen_random_uuid();
      v_comp_site := CASE WHEN i % 2 = 0 THEN v_site_docs ELSE v_site_shop END;
      INSERT INTO session (session_id, website_id, browser, os, device, country, created_at)
      VALUES (v_comp_sid, v_comp_site, v_browser, 'Mac OS', 'desktop', v_country, now() - ((i % 25) || ' days')::interval);
      INSERT INTO website_event (event_id, website_id, session_id, visit_id, created_at, url_path, event_type, hostname)
      VALUES (
        gen_random_uuid(), v_comp_site, v_comp_sid, gen_random_uuid(), now() - ((i % 25) || ' days')::interval,
        CASE WHEN v_comp_site = v_site_docs THEN '/docs/quickstart' ELSE '/products/pro' END, 1,
        CASE WHEN v_comp_site = v_site_docs THEN 'docs.venus.dev' ELSE 'shop.aphelion.io' END
      );
    END IF;
  END LOOP;

  -- Replays & Heatmaps on Venus Cloud
  FOR i IN 1..8 LOOP
    SELECT session_id, visit_id INTO v_sid, v_vid FROM website_event WHERE website_id = v_site_cloud AND created_at > now() - interval '7 days' LIMIT 1 OFFSET (i * 15);
    IF v_sid IS NOT NULL THEN
      INSERT INTO session_replay (replay_id, website_id, session_id, visit_id, chunk_index, event_count, events, started_at, ended_at)
      VALUES (
        gen_random_uuid(), v_site_cloud, v_sid, v_vid, 0, 3,
        decode('1f8b08000000000000038bae562aa92c4855b232d1512ac9cc4d2d2e49cc2d50b232343030d0514a492c4954b2aa562acf4c29c9000a9a980005335233d3334a94ac2c0d0c6a6b7560da8d50b59b0225e172c62872264640b95800deca576a78000000', 'hex'),
        now() - ((i * 5) || ' hours')::interval,
        now() - ((i * 5) || ' hours')::interval + interval '48 seconds'
      );
    END IF;
  END LOOP;

  FOR i IN 1..45 LOOP
    SELECT session_id, visit_id INTO v_sid, v_vid FROM website_event WHERE website_id = v_site_cloud LIMIT 1 OFFSET i;
    INSERT INTO heatmap_event (heatmap_event_id, website_id, session_id, visit_id, url_path, event_type, x, y, page_x, page_y, page_w, page_h, viewport_w, viewport_h, scroll_pct, created_at)
    VALUES (
      gen_random_uuid(), v_site_cloud, v_sid, v_vid,
      CASE WHEN i % 2 = 0 THEN '/' ELSE '/pricing' END, 1,
      240 + (i * 23 % 980), 160 + (i * 37 % 560),
      240 + (i * 23 % 980), 160 + (i * 37 % 560),
      1440, 2400, 1440, 900, 20 + (i * 7 % 80), now() - ((i % 7) || ' days')::interval
    );
  END LOOP;

  -- Funnels, Goals, Boards, Links, Pixels, Error Issues
  INSERT INTO report (report_id, user_id, website_id, type, name, description, parameters, created_at)
  VALUES
    (v_funnel_1, v_admin_id, v_site_cloud, 'funnel', 'Signup & Pro Checkout Funnel', 'Landing -> Pricing -> Checkout conversion',
     '{"window":60,"steps":[{"type":"path","value":"/"},{"type":"path","value":"/pricing"},{"type":"event","value":"checkout"}]}'::jsonb, now() - interval '14 days'),
    (v_funnel_2, v_admin_id, v_site_cloud, 'funnel', 'Docs Onboarding Funnel', 'Home -> Quickstart -> API Reference',
     '{"window":60,"steps":[{"type":"path","value":"/"},{"type":"path","value":"/docs/getting-started"},{"type":"path","value":"/docs/api"}]}'::jsonb, now() - interval '10 days'),
    (v_goal_1, v_admin_id, v_site_cloud, 'goal', 'Pro Subscription Checkout', 'Completed Stripe checkout event',
     '{"type":"event","value":"checkout"}'::jsonb, now() - interval '14 days'),
    (v_goal_2, v_admin_id, v_site_cloud, 'goal', 'Free Trial Signups', 'New account signup events',
     '{"type":"event","value":"signup"}'::jsonb, now() - interval '14 days');

  INSERT INTO board (board_id, type, name, description, parameters, user_id, created_at)
  VALUES
    (v_board_1, 'mixed', 'Executive Growth Board', 'Weekly KPI overview and revenue pacing',
     '{"widgets":["overview","revenue","funnel"]}'::jsonb, v_admin_id, now() - interval '7 days');

  INSERT INTO error_issue (issue_id, website_id, fingerprint, grouping_version, title, status, created_at)
  VALUES
    (v_issue_1, v_site_cloud, 'fp-demo-typeerror', 1, 'TypeError: Cannot read properties of undefined (reading ''metrics'')', 'unresolved', now() - interval '3 days'),
    (v_issue_2, v_site_cloud, 'fp-demo-chunkload', 1, 'ChunkLoadError: Loading chunk 42 failed after deploy', 'resolved', now() - interval '6 days'),
    (v_issue_3, v_site_cloud, 'fp-demo-network', 1, 'NetworkError: Fetch request to /api/send timed out', 'unresolved', now() - interval '1 day');

  INSERT INTO error_event (event_id, issue_id, website_id, session_id, visit_id, name, message, stack, frames, tags, handled, url_path, release, environment, browser, os, device, created_at)
  SELECT
    gen_random_uuid(), v_issue_1, v_site_cloud, s.session_id, gen_random_uuid(),
    'TypeError', 'Cannot read properties of undefined (reading ''metrics'')',
    E'TypeError: Cannot read properties of undefined (reading ''metrics'')\n    at renderChart (https://venus.analytics/assets/chart.js:142:19)\n    at mountDashboard (https://venus.analytics/assets/app.js:88:7)',
    '[]'::jsonb, '{}'::jsonb, false, '/pricing', '1.0.0', 'production', coalesce(s.browser, 'chrome'), coalesce(s.os, 'Mac OS'), coalesce(s.device, 'desktop'), now() - interval '2 hours'
  FROM session s WHERE s.website_id = v_site_cloud LIMIT 12;

  INSERT INTO error_event (event_id, issue_id, website_id, session_id, visit_id, name, message, stack, frames, tags, handled, url_path, release, environment, browser, os, device, created_at)
  SELECT
    gen_random_uuid(), v_issue_2, v_site_cloud, s.session_id, gen_random_uuid(),
    'ChunkLoadError', 'Loading chunk 42 failed after deploy',
    E'ChunkLoadError: Loading chunk 42 failed\n    at __webpack_require__.f.j (https://venus.analytics/assets/runtime.js:19:4)',
    '[]'::jsonb, '{}'::jsonb, true, '/docs/api', '0.9.4', 'production', coalesce(s.browser, 'chrome'), coalesce(s.os, 'Mac OS'), coalesce(s.device, 'desktop'), now() - interval '5 days'
  FROM session s WHERE s.website_id = v_site_cloud LIMIT 5;

  INSERT INTO error_event (event_id, issue_id, website_id, session_id, visit_id, name, message, stack, frames, tags, handled, url_path, release, environment, browser, os, device, created_at)
  SELECT
    gen_random_uuid(), v_issue_3, v_site_cloud, s.session_id, gen_random_uuid(),
    'NetworkError', 'Fetch request to /api/send timed out',
    E'NetworkError: Fetch request to /api/send timed out\n    at sendBeacon (https://venus.analytics/script.js:31:11)',
    '[]'::jsonb, '{}'::jsonb, true, '/checkout', '1.0.0', 'production', coalesce(s.browser, 'chrome'), coalesce(s.os, 'Mac OS'), coalesce(s.device, 'desktop'), now() - interval '4 hours'
  FROM session s WHERE s.website_id = v_site_cloud LIMIT 4;

  INSERT INTO link (link_id, user_id, name, url, slug, created_at)
  VALUES
    (v_link_1, v_admin_id, 'Venus v1.0 Announcement', 'https://venus.analytics/blog/rust-analytics', 'v1-launch', now() - interval '5 days'),
    (v_link_2, v_admin_id, 'Docs Quickstart', 'https://docs.venus.dev/getting-started', 'docs', now() - interval '3 days');

  INSERT INTO pixel (pixel_id, user_id, name, slug, created_at)
  VALUES (v_pixel_1, v_admin_id, 'Release Newsletter Digest', 'digest-pixel', now() - interval '4 days');
END $$;
SQL

echo "✔ Seeded realistic 30-day multi-website Venus demo dataset"
