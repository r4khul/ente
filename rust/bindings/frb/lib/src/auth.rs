use flutter_rust_bridge::frb;

#[frb(non_opaque)]
pub enum AuthError {
    Other { message: String },
}

impl From<ente_auth::Error> for AuthError {
    fn from(error: ente_auth::Error) -> Self {
        Self::Other {
            message: ente_core::error::chain(&error),
        }
    }
}

#[frb(non_opaque)]
pub struct GoogleAuthMigration {
    pub otpauth_uris: Vec<String>,
    pub batch_id: i32,
    pub batch_size: i32,
    pub batch_index: i32,
}

#[frb(sync)]
pub fn parse_google_auth_migration(uri: String) -> Result<GoogleAuthMigration, AuthError> {
    let migration = ente_auth::google_auth::parse_migration(&uri)?;
    Ok(GoogleAuthMigration {
        otpauth_uris: migration.otpauth_uris,
        batch_id: migration.batch_id,
        batch_size: migration.batch_size,
        batch_index: migration.batch_index,
    })
}
