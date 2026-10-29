use super::{files::collection, *};

#[test]
fn album_link_appends_the_album_key_to_the_public_url() {
    let mut server = mockito::Server::new();
    let home = TestHome::new();
    home.seed(&server.url());
    let key = Key::generate();
    let mut shared = collection(1, "Holidays", &key);
    shared["publicURLs"] = json!([
        {"url": "https://albums.ente.com/?t=token", "enableDownload": true, "passwordEnabled": false}
    ]);
    let albums = server
        .mock("GET", "/collections/v2")
        .match_query(mockito::Matcher::Any)
        .with_body(json!({"collections": [shared, collection(2, "Private", &key)]}).to_string())
        .expect_at_least(1)
        .create();
    let url = home.json(&["photos", "album", "link", "Holidays"])["url"]
        .as_str()
        .unwrap()
        .to_owned();
    assert!(
        url.starts_with("https://albums.ente.com/?t=token#"),
        "{url}"
    );
    let link = ente_collections::parse_public_album_share_url(&url).unwrap();
    assert_eq!(link.access_token, "token");
    assert_eq!(link.collection_key, key);
    assert_eq!(
        success(home.run(&["photos", "album", "link", "1", "--offline"])).stdout,
        format!("{url}\n").into_bytes()
    );
    assert!(
        failure(&home.run(&["photos", "album", "link", "Private"]))
            .contains("album 2 has no public link")
    );
    assert!(
        failure(&home.run(&["photos", "album", "link", "missing"])).contains("no album matches")
    );
    albums.assert();
}
