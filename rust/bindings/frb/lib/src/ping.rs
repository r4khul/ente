use ente_core::http::{self, ApiConfig};
use flutter_rust_bridge::frb;

#[frb(non_opaque)]
pub enum PingError {
    Other { message: String },
}

impl From<http::PingError> for PingError {
    fn from(error: http::PingError) -> Self {
        Self::Other {
            message: ente_core::error::chain(&error),
        }
    }
}

pub async fn ping_server(
    origin: String,
    user_agent: Option<String>,
    client_package: Option<String>,
    client_version: Option<String>,
) -> Result<(), PingError> {
    let mut config = ApiConfig::new(origin);
    config.user_agent = user_agent;
    config.client_package = client_package;
    config.client_version = client_version;
    http::ping(config).await.map_err(Into::into)
}
