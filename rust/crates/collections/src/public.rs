use ente_core::{
    b64,
    crypto::{Salt, argon},
    http::{self, Api},
};
use serde::Deserialize;
use serde_json::json;

use crate::{
    Error, Result,
    client::{Collection, FilePage, file_page},
};

pub async fn info(api: &Api) -> Result<Collection> {
    #[derive(Deserialize)]
    struct Response {
        collection: Collection,
    }
    let response: Response = http::retry(|| async {
        api.get("/public-collection/info")
            .send()
            .await?
            .error_for_code()
            .await?
            .json()
            .await
    })
    .await?;
    Ok(response.collection)
}

pub async fn verify_password(api: &Api, collection: &Collection, password: &str) -> Result<String> {
    let public_url = collection.public_urls.first();
    let (Some(nonce), Some(mem_limit), Some(ops_limit)) = (
        public_url.and_then(|url| url.nonce.as_deref()),
        public_url.and_then(|url| url.mem_limit),
        public_url.and_then(|url| url.ops_limit),
    ) else {
        return Err(Error::InvalidCollection {
            id: collection.id,
            reason: "public link has no password parameters",
        });
    };
    let salt = Salt::try_from_slice(&b64::decode(nonce)?)?;
    let hash = argon::derive_key(
        password,
        &salt,
        argon::Params {
            mem_limit,
            ops_limit,
        },
    )?;
    #[derive(Deserialize)]
    #[serde(rename_all = "camelCase")]
    struct Response {
        jwt_token: String,
    }
    let response: Response = http::retry(|| async {
        api.post("/public-collection/verify-password")
            .json(&json!({ "passHash": b64::encode(hash.as_bytes()) }))
            .send()
            .await?
            .error_for_code()
            .await?
            .json()
            .await
    })
    .await
    .map_err(|error| {
        if error.status_code() == Some(401) {
            Error::IncorrectPassword
        } else {
            error.into()
        }
    })?;
    Ok(response.jwt_token)
}

pub async fn files_diff(api: &Api, collection_id: i64, since: i64) -> Result<FilePage> {
    file_page(
        api,
        "/public-collection/diff",
        &[("sinceTime", since)],
        collection_id,
        since,
    )
    .await
}
