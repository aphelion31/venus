use std::sync::Arc;

use axum::{
    Json,
    http::StatusCode,
    response::{IntoResponse, Response},
};
use serde_json::json;
use sqlx::PgPool;

const DEFAULT_PLACEHOLDER_SECRET: &str = "replace-me-with-a-random-string";

/// Runtime configuration loaded from environment variables.
#[derive(Clone, Debug)]
pub struct Config {
    pub database_url: String,
    pub bind: String,
    #[allow(dead_code)]
    pub app_secret: String,
    pub derived_secret: String,
    pub web_url: String,
    pub db_pool: u32,
}

impl Config {
    /// Load configuration from environment, validating `APP_SECRET` using Umami's rules.
    pub fn from_env() -> anyhow::Result<Self> {
        let app_secret = std::env::var("APP_SECRET").unwrap_or_default();
        validate_app_secret(&app_secret)?;
        let derived_secret = crate::crypto::derive_secret(&app_secret);

        let database_url = std::env::var("DATABASE_URL").unwrap_or_else(|_| "postgres://localhost/venus".to_string());
        let bind = std::env::var("BIND").unwrap_or_else(|_| "0.0.0.0:3000".to_string());
        let web_url = std::env::var("WEB_URL").unwrap_or_else(|_| "http://localhost:3000".to_string());
        let db_pool = std::env::var("DB_POOL")
            .ok()
            .and_then(|v| v.parse::<u32>().ok())
            .filter(|&n| n > 0)
            .unwrap_or(20);

        Ok(Self {
            database_url,
            bind,
            app_secret,
            derived_secret,
            web_url,
            db_pool,
        })
    }
}

/// Reject missing, blank, or placeholder `APP_SECRET` matching `umami/src/lib/app-secret.ts`.
pub fn validate_app_secret(value: &str) -> anyhow::Result<()> {
    let trimmed = value.trim();
    if trimmed.is_empty() || trimmed == DEFAULT_PLACEHOLDER_SECRET {
        anyhow::bail!(
            "APP_SECRET must be set to a non-empty secret and cannot use the default placeholder. \
             Generate one with \"openssl rand -hex 32\" and set APP_SECRET in your environment or .env file."
        );
    }
    Ok(())
}

/// Shared application state passed to Axum handlers.
#[derive(Clone)]
pub struct AppState {
    pub db: PgPool,
    #[allow(dead_code)]
    pub config: Arc<Config>,
}

/// HTTP error formatted in Umami's `{"error": {"message", "code", "status"}}` envelope.
#[derive(Debug)]
pub struct ApiError {
    pub status: StatusCode,
    pub code: &'static str,
    pub message: String,
}

impl ApiError {
    #[allow(dead_code)]
    pub fn bad_request(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::BAD_REQUEST,
            code: "bad-request",
            message: message.into(),
        }
    }

    #[allow(dead_code)]
    pub fn unauthorized(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::UNAUTHORIZED,
            code: "unauthorized",
            message: message.into(),
        }
    }

    #[allow(dead_code)]
    pub fn forbidden(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::FORBIDDEN,
            code: "forbidden",
            message: message.into(),
        }
    }

    #[allow(dead_code)]
    pub fn not_found(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::NOT_FOUND,
            code: "not-found",
            message: message.into(),
        }
    }

    #[allow(dead_code)]
    pub fn payload_too_large(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::PAYLOAD_TOO_LARGE,
            code: "payload-too-large",
            message: message.into(),
        }
    }

    pub fn not_implemented(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::NOT_IMPLEMENTED,
            code: "not-implemented",
            message: message.into(),
        }
    }

    pub fn service_unavailable(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::SERVICE_UNAVAILABLE,
            code: "service-unavailable",
            message: message.into(),
        }
    }

    #[allow(dead_code)]
    pub fn server_error(message: impl Into<String>) -> Self {
        Self {
            status: StatusCode::INTERNAL_SERVER_ERROR,
            code: "server-error",
            message: message.into(),
        }
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        let body = json!({
            "error": {
                "message": self.message,
                "code": self.code,
                "status": self.status.as_u16(),
            }
        });
        (self.status, Json(body)).into_response()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_empty_and_placeholder_app_secret() {
        assert!(validate_app_secret("").is_err());
        assert!(validate_app_secret("   ").is_err());
        assert!(validate_app_secret(DEFAULT_PLACEHOLDER_SECRET).is_err());
        assert!(validate_app_secret("venus-custom-secret").is_ok());
    }
}
