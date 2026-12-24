use ente_core::crypto::{Salt, argon};

use super::{
    files::{collection, remote_file},
    *,
};

const TOKEN: &str = "AbCdEf";

fn public_album(key: &Key, public_url: Value) -> (Value, String) {
    let mut album = collection(1, "Holidays", key);
    album["publicURLs"] = json!([public_url]);
    let link = ente_collections::public_album_share_url(
        &format!("https://albums.ente.com/?t={TOKEN}"),
        key,
    );
    (album, link)
}

fn info(server: &mut mockito::ServerGuard, album: &Value) -> mockito::Mock {
    server
        .mock("GET", "/public-collection/info")
        .match_header("x-auth-access-token", TOKEN)
        .match_header("x-auth-token", mockito::Matcher::Missing)
        .with_body(json!({"collection": album, "referralCode": "REF"}).to_string())
        .expect_at_least(1)
        .create()
}

fn page(server: &mut mockito::ServerGuard, since: i64, diff: Value, more: bool) -> mockito::Mock {
    server
        .mock("GET", "/public-collection/diff")
        .match_header("x-auth-access-token", TOKEN)
        .match_query(mockito::Matcher::UrlEncoded(
            "sinceTime".into(),
            since.to_string(),
        ))
        .with_body(json!({"diff": diff, "hasMore": more}).to_string())
        .expect_at_least(1)
        .create()
}

#[test]
fn public_albums_are_read_and_downloaded_without_an_account() {
    let mut server = mockito::Server::new();
    let home = TestHome::new();
    let host = server.url();
    let key = Key::generate();
    let (album, link) = public_album(
        &key,
        json!({"url": format!("https://albums.ente.com/?t={TOKEN}"), "enableDownload": true, "passwordEnabled": false}),
    );
    let info = info(&mut server, &album);
    let original = b"original bytes";
    let (first, encrypted) = remote_file(10, &key, original);
    let mut second = first.clone();
    second["id"] = json!(11);
    second["updationTime"] = json!(30);
    let mut removed = second.clone();
    removed["updationTime"] = json!(40);
    removed["isDeleted"] = json!(true);
    let page_one = page(&mut server, 0, json!([first, second]), true);
    let page_two = page(&mut server, 30, json!([removed]), false);

    let view = home.json(&["photos", "public", "view", &link, "--host", &host]);
    assert_eq!(view["id"], "1");
    assert_eq!(view["name"], "Holidays");
    assert_eq!(view["type"], "album");
    assert!(view.get("ownerId").is_none() && view.get("visibility").is_none());

    let listed = home.json(&["photos", "public", "file", "list", &link, "--host", &host]);
    assert_eq!(listed.as_array().unwrap().len(), 1);
    assert_eq!(listed[0]["id"], "10");
    assert_eq!(listed[0]["name"], "Edited 🌧.jpg");
    assert_eq!(
        listed[0]["location"],
        json!({"latitude": 12.5, "longitude": 0.0})
    );
    for hidden in ["key", "ownerId", "albumIds", "hash", "visibility"] {
        assert!(listed[0].get(hidden).is_none(), "{hidden}");
    }

    let signed = server
        .mock("GET", "/public-collection/files/download/v3/10")
        .match_header("x-auth-access-token", TOKEN)
        .with_body(json!({"url": format!("{host}/original")}).to_string())
        .create();
    let object = server
        .mock("GET", "/original")
        .match_header("x-auth-access-token", mockito::Matcher::Missing)
        .with_body(encrypted)
        .create();
    let output_dir = tempfile::tempdir().unwrap();
    let path = output_dir.path().join("original.jpg");
    let result = home.json(&[
        "photos",
        "public",
        "file",
        "download",
        &link,
        "Edited 🌧.jpg",
        "--output",
        path.to_str().unwrap(),
        "--host",
        &host,
    ]);
    assert_eq!(
        result,
        json!({"id": "10", "output": path, "bytes": original.len()})
    );
    assert_eq!(fs::read(&path).unwrap(), original);
    assert!(
        failure(&home.run(&[
            "photos", "public", "file", "download", &link, "11", "--output", "x", "--host", &host
        ]))
        .contains("no file matches")
    );
    assert_eq!(fs::read_dir(home.dir.path()).unwrap().count(), 0);
    info.assert();
    page_one.assert();
    page_two.assert();
    signed.assert();
    object.assert();
}

#[test]
fn public_album_arguments_are_validated_before_any_request() {
    let home = TestHome::new();
    let key = Key::generate();
    let (_, link) = public_album(&key, json!({"url": "https://albums.ente.com/?t=AbCdEf"}));
    let no_key = link.split('#').next().unwrap().to_owned();
    assert!(
        failure(&home.run(&[
            "photos",
            "public",
            "view",
            &no_key,
            "--host",
            "http://127.0.0.1:9"
        ]))
        .contains("missing collection key")
    );
    assert!(
        failure(&home.run(&["photos", "public", "view", &link, "--offline"]))
            .contains("network access")
    );
    assert!(
        failure(&home.run(&["photos", "public", "view", &link, "--account", "home"]))
            .contains("--account does not apply")
    );
    assert_eq!(fs::read_dir(home.dir.path()).unwrap().count(), 0);
}

#[test]
fn password_protected_public_albums_require_the_password() {
    let mut server = mockito::Server::new();
    let home = TestHome::new();
    let host = server.url();
    let key = Key::generate();
    let salt = Salt::try_from_slice(&[7u8; Salt::BYTES]).unwrap();
    let params = argon::Params {
        mem_limit: 16_384,
        ops_limit: 1,
    };
    let (album, link) = public_album(
        &key,
        json!({
            "url": format!("https://albums.ente.com/?t={TOKEN}"), "enableDownload": false,
            "passwordEnabled": true, "nonce": b64::encode(salt.as_bytes()),
            "memLimit": params.mem_limit, "opsLimit": params.ops_limit
        }),
    );
    let info = info(&mut server, &album);
    let hash = b64::encode(
        argon::derive_key("open sesame", &salt, params)
            .unwrap()
            .as_bytes(),
    );
    let verified = server
        .mock("POST", "/public-collection/verify-password")
        .match_header("x-auth-access-token", TOKEN)
        .match_body(mockito::Matcher::Json(json!({"passHash": hash})))
        .with_body(json!({"jwtToken": "JWT"}).to_string())
        .expect_at_least(1)
        .create();
    let wrong = b64::encode(
        argon::derive_key("wrong", &salt, params)
            .unwrap()
            .as_bytes(),
    );
    let rejected = server
        .mock("POST", "/public-collection/verify-password")
        .match_body(mockito::Matcher::Json(json!({"passHash": wrong})))
        .with_status(401)
        .with_body(json!({"message": "invalid password"}).to_string())
        .create();
    let files = server
        .mock("GET", "/public-collection/diff")
        .match_header("x-auth-access-token-jwt", "JWT")
        .match_query(mockito::Matcher::Any)
        .with_body(json!({"diff": [], "hasMore": false}).to_string())
        .create();
    let list = [
        "photos", "public", "file", "list", &link, "--host", &host, "--json",
    ];
    assert_eq!(
        success(
            home.command(&list)
                .env("ENTE_CLI_PASSWORD", "open sesame")
                .output()
                .unwrap()
        )
        .stdout,
        b"[]\n"
    );
    assert!(
        failure(
            &home
                .command(&list)
                .env("ENTE_CLI_PASSWORD", "wrong")
                .output()
                .unwrap()
        )
        .contains("incorrect album password")
    );
    assert!(
        failure(&home.run(&[
            "photos",
            "public",
            "view",
            &link,
            "--host",
            &host,
            "--no-input"
        ]))
        .contains("ENTE_CLI_PASSWORD")
    );
    let disabled = failure(
        &home
            .command(&[
                "photos", "public", "file", "download", &link, "10", "--output", "x", "--host",
                &host,
            ])
            .env("ENTE_CLI_PASSWORD", "open sesame")
            .output()
            .unwrap(),
    );
    assert!(disabled.contains("downloads are disabled"), "{disabled}");
    info.assert();
    verified.assert();
    rejected.assert();
    files.assert();
}
