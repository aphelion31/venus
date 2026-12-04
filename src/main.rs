mod admin;
mod analytics;
mod auth;
mod common;
mod crypto;
mod detect;
mod entities;
mod errors_realtime;
mod favicon;
mod filters;
mod funnels_goals;
mod ingest;
mod mcp_compat;
mod replays_heatmaps;
mod retention_journeys;
mod revenue_utm_perf;
mod sessions_events;
mod teams;
mod two_factor;
mod users;
mod websites;

use std::{net::SocketAddr, path::PathBuf, sync::Arc};

use axum::{
    Json, Router,
    extract::State,
    http::{HeaderName, Method, header},
    routing::{any, get},
};
use common::{ApiError, AppState, Config, GeoIpState};
use serde_json::{Value, json};
use sqlx::{PgPool, postgres::PgPoolOptions};
use tower_http::{
    cors::{Any, CorsLayer},
    services::{ServeDir, ServeFile},
    trace::TraceLayer,
};
use uuid::Uuid;

const MIGRATIONS: &[(&str, &str)] = &[
    ("0001_schema", include_str!("../migrations/0001_schema.sql")),
    ("0002_venus_compat", include_str!("../migrations/0002_venus_compat.sql")),
];

fn cors_layer() -> CorsLayer {
    let methods = [
        Method::GET,
        Method::DELETE,
        Method::POST,
        Method::PUT,
        Method::PATCH,
        Method::OPTIONS,
    ];
    let headers = [
        header::ACCEPT,
        header::ACCEPT_ENCODING,
        header::AUTHORIZATION,
        header::CONTENT_TYPE,
        header::ORIGIN,
        header::USER_AGENT,
        HeaderName::from_static("x-umami-share-token"),
        HeaderName::from_static("x-umami-share-context"),
        HeaderName::from_static("x-umami-cache"),
    ];
    CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(methods)
        .allow_headers(headers)
}

/// Build the Axum router with API routes, ingestion, MCP, and static SPA fallback.
pub fn app(state: AppState) -> Router {
    let config = Arc::clone(&state.config);
    let web_dir = PathBuf::from(&config.web_dir);
    let spa = ServeDir::new(&web_dir).fallback(ServeFile::new(web_dir.join("index.html")));
    Router::new()
        .route("/health", get(health))
        .route("/ready", get(ready))
        .route("/api/heartbeat", get(heartbeat))
        .merge(auth::routes())
        .merge(two_factor::routes())
        .merge(users::routes())
        .merge(teams::routes())
        .merge(admin::routes())
        .merge(websites::routes())
        .merge(favicon::routes())
        .merge(analytics::routes())
        .merge(sessions_events::routes())
        .merge(entities::routes())
        .merge(funnels_goals::routes())
        .merge(retention_journeys::routes())
        .merge(revenue_utm_perf::routes())
        .merge(replays_heatmaps::routes())
        .merge(errors_realtime::routes())
        .merge(mcp_compat::routes())
        .merge(ingest::routes(&config))
        .route("/api/{*rest}", any(api_not_implemented))
        .fallback_service(spa)
        .layer(cors_layer())
        .layer(TraceLayer::new_for_http())
        .with_state(state)
}

async fn health() -> Json<Value> {
    Json(json!({ "ok": true }))
}

async fn ready(State(state): State<AppState>) -> Result<Json<Value>, ApiError> {
    sqlx::query("SELECT 1")
        .execute(&state.db)
        .await
        .map_err(|e| ApiError::service_unavailable(format!("database unavailable: {e}")))?;
    Ok(Json(json!({ "ok": true })))
}

async fn heartbeat() -> Json<Value> {
    Json(json!({ "ok": true }))
}

async fn api_not_implemented() -> ApiError {
    ApiError::not_implemented("Not implemented in Venus yet")
}

/// Apply embedded SQL migrations once each.
/// On an existing Umami database (`"user"` and `website_event` already exist), `0001_schema` is
/// recorded as applied so only compatibility additions run.
async fn migrate(db: &PgPool) -> anyhow::Result<()> {
    sqlx::query(
        "CREATE TABLE IF NOT EXISTS venus_migrations (name text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())",
    )
    .execute(db)
    .await?;

    let existing_umami: (bool,) = sqlx::query_as(
        r#"SELECT to_regclass('public."user"') IS NOT NULL AND to_regclass('public.website_event') IS NOT NULL"#,
    )
    .fetch_one(db)
    .await?;

    if existing_umami.0 {
        sqlx::query("INSERT INTO venus_migrations (name) VALUES ('0001_schema') ON CONFLICT DO NOTHING")
            .execute(db)
            .await?;
    }

    for (name, sql) in MIGRATIONS {
        let done: (bool,) = sqlx::query_as("SELECT EXISTS (SELECT 1 FROM venus_migrations WHERE name = $1)")
            .bind(name)
            .fetch_one(db)
            .await?;
        if done.0 {
            continue;
        }
        tracing::info!("applying migration {name}");
        let mut tx = db.begin().await?;
        sqlx::raw_sql(sql).execute(&mut *tx).await?;
        sqlx::query("INSERT INTO venus_migrations (name) VALUES ($1)")
            .bind(name)
            .execute(&mut *tx)
            .await?;
        tx.commit().await?;
    }

    Ok(())
}

/// Seed or update an admin user with an Argon2id password hash.
async fn seed_admin(db: &PgPool, username: &str, password: &str) -> anyhow::Result<()> {
    let normalized = username.trim().to_lowercase();
    if normalized.is_empty() {
        anyhow::bail!("username cannot be empty");
    }
    if password.is_empty() {
        anyhow::bail!("password cannot be empty");
    }

    let hash = crypto::hash_password(password)?;
    let user_id = Uuid::new_v4();

    sqlx::query(
        r#"
        INSERT INTO "user" ("user_id", "username", "password", "role")
        VALUES ($1, $2, $3, 'admin')
        ON CONFLICT ("username") DO UPDATE
        SET "password" = EXCLUDED."password",
            "role" = 'admin',
            "deleted_at" = NULL,
            "updated_at" = now()
        "#,
    )
    .bind(user_id)
    .bind(&normalized)
    .bind(&hash)
    .execute(db)
    .await?;

    println!("seeded admin user '{normalized}'");
    Ok(())
}

async fn shutdown_signal() {
    let ctrl_c = async {
        let _ = tokio::signal::ctrl_c().await;
    };

    #[cfg(unix)]
    let terminate = async {
        if let Ok(mut sig) = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate()) {
            sig.recv().await;
        }
    };

    #[cfg(not(unix))]
    let terminate = std::future::pending::<()>();

    tokio::select! {
        _ = ctrl_c => {},
        _ = terminate => {},
    }
    tracing::info!("shutdown signal received");
}

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let default_filter = std::env::var("RUST_LOG").unwrap_or_else(|_| "info,tower_http=warn".to_string());
    tracing_subscriber::fmt().with_env_filter(default_filter).init();

    let config = Arc::new(Config::from_env()?);
    let db = PgPoolOptions::new()
        .max_connections(config.db_pool)
        .connect(&config.database_url)
        .await?;

    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("migrate") => {
            migrate(&db).await?;
            println!("migrations up to date");
            return Ok(());
        }
        Some("seed") => {
            if args.len() != 3 {
                anyhow::bail!("usage: venus seed <username> <password>");
            }
            migrate(&db).await?;
            seed_admin(&db, &args[1], &args[2]).await?;
            return Ok(());
        }
        Some(other) => {
            anyhow::bail!("unknown command '{other}' (expected none, 'migrate', or 'seed <username> <password>')");
        }
        None => {}
    }

    migrate(&db).await?;

    let state = AppState {
        db: db.clone(),
        config: Arc::clone(&config),
        geoip: GeoIpState::from_config(&config),
    };
    let listener = tokio::net::TcpListener::bind(&config.bind).await?;
    tracing::info!(
        "venus listening on {} (WEB_URL={}, WEB_DIR={}, secret_id={})",
        config.bind,
        config.web_url,
        config.web_dir,
        &config.derived_secret[..8]
    );

    axum::serve(listener, app(state).into_make_service_with_connect_info::<SocketAddr>())
        .with_graceful_shutdown(shutdown_signal())
        .await?;

    db.close().await;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn router_builds_without_route_conflicts() {
        let pool = PgPoolOptions::new()
            .connect_lazy("postgres://localhost/venus_test")
            .expect("lazy pool");
        let cfg = Config {
            database_url: String::new(),
            bind: "127.0.0.1:0".to_string(),
            app_secret: "test-secret".to_string(),
            derived_secret: crypto::derive_secret("test-secret"),
            web_url: "http://127.0.0.1:3000".to_string(),
            db_pool: 5,
            two_factor_encryption_key: None,
            disable_login: false,
            disable_bot_check: false,
            disable_ip_collection: false,
            skip_location_headers: false,
            ignore_ips: Vec::new(),
            ignore_hostnames: Vec::new(),
            ignore_asns: Vec::new(),
            client_ip_header: None,
            trusted_proxy_presets: Vec::new(),
            num_proxies: None,
            trusted_proxies: Vec::new(),
            geolite_db_path: None,
            geolite_asn_db_path: None,
            salt_rotation: "month".to_string(),
            tracker_script_names: vec!["/custom.js".to_string()],
            collect_api_endpoint: Some("/api/collect".to_string()),
            mcp_enabled: true,
            web_dir: "web/build/client".to_string(),
        };
        let _router = app(AppState {
            db: pool,
            config: Arc::new(cfg),
            geoip: GeoIpState::default(),
        });
    }
}
