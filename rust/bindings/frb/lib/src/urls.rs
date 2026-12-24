use flutter_rust_bridge::frb;

#[frb(sync)]
pub fn normalize_api_origin(host: String) -> Result<String, String> {
    ente_core::urls::normalize_api_origin(&host).map_err(|error| ente_core::error::chain(&error))
}
