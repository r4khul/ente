use std::io::Seek;

use anyhow::{Context, Result, ensure};
use ente_accounts::DEFAULT_API_ORIGIN;
use ente_collections::{client::Collection as RemoteCollection, public};
use ente_core::http::{Api, ApiConfig, Auth, Http};
use ente_photos::{collections, files};

use crate::{
    api,
    args::{Options, PublicCommand, PublicFileCommand},
    output::{self, MAX_CANDIDATES, PublicAlbumView, PublicFileView, select},
    password,
};

use super::save_download;

pub async fn run(
    command: PublicCommand,
    host: Option<String>,
    selected: Option<&str>,
    options: &Options,
) -> Result<()> {
    ensure!(!options.offline, "public albums require network access");
    ensure!(
        selected.is_none(),
        "--account does not apply to public albums"
    );
    let link = match &command {
        PublicCommand::View { link }
        | PublicCommand::File {
            command: PublicFileCommand::List { link, .. } | PublicFileCommand::Download { link, .. },
        } => link,
    };
    let link = ente_collections::parse_public_album_share_url(link)?;
    let api = Api::new(
        Http::new()?,
        ApiConfig {
            origin: api::normalize_host(host.as_deref().unwrap_or(DEFAULT_API_ORIGIN))?,
            client_package: None,
            client_version: None,
            user_agent: Some(api::USER_AGENT.into()),
            auth: Some(Auth::PublicAlbum {
                access_token: link.access_token.clone(),
                jwt: None,
                link_device: None,
            }),
        },
    );
    let remote = public::info(&api)
        .await
        .context("cannot open the public album")?;
    let public_url = remote
        .public_urls
        .first()
        .context("the public link is no longer active")?;
    if public_url.password_enabled {
        unlock(&api, &link.access_token, &remote, options).await?;
    }
    let (key, documents) = collections::decrypt_with(&remote, link.collection_key)?;
    let album = collections::interpret(&remote, &key, &documents, 0)?;
    match command {
        PublicCommand::View { .. } => {
            let album = PublicAlbumView::try_from(album)?;
            if options.json {
                output::json(&album)
            } else {
                output::public_album(&album)
            }
        }
        PublicCommand::File { command } => {
            if let PublicFileCommand::Download { .. } = command {
                ensure!(
                    public_url.enable_download,
                    "downloads are disabled for this public link"
                );
            }
            let (files, incomplete) = album_files(&api, &album).await?;
            match command {
                PublicFileCommand::List { args, .. } => {
                    output::public_files(
                        files.into_iter().map(PublicFileView::new),
                        &args,
                        options.json,
                    )?;
                    ensure!(!incomplete, "file list is incomplete");
                    Ok(())
                }
                PublicFileCommand::Download { file, output, .. } => {
                    let file = select(
                        files
                            .into_iter()
                            .filter(|f| f.id.to_string() == file || f.name == file)
                            .take(MAX_CANDIDATES + 1)
                            .collect(),
                        &file,
                        "file",
                        "Use an ID.",
                        |f| (f.id, f.name.clone()),
                    )?;
                    save_download(&file, &output, options, async |temporary| {
                        files::download_public(&api, file.id, &file.key, &file.header, || {
                            let file = temporary.as_file_mut();
                            file.set_len(0)?;
                            file.rewind()?;
                            file.try_clone()
                        })
                        .await
                        .with_context(|| format!("cannot download file {}", file.id))?;
                        Ok(())
                    })
                    .await
                }
            }
        }
    }
}

async fn unlock(
    api: &Api,
    access_token: &str,
    collection: &RemoteCollection,
    options: &Options,
) -> Result<()> {
    let supplied = password::supplied("Album password", options)?;
    let retry = supplied.is_none();
    let mut password = match supplied {
        Some(password) => password,
        None => password::prompt("Album password", false)?,
    };
    loop {
        match public::verify_password(api, collection, &password).await {
            Ok(jwt) => {
                api.set_auth(Some(Auth::PublicAlbum {
                    access_token: access_token.to_owned(),
                    jwt: Some(jwt),
                    link_device: None,
                }));
                return Ok(());
            }
            Err(error @ ente_collections::Error::IncorrectPassword) if retry => {
                eprintln!("{error}");
                password = password::prompt("Album password", false)?;
            }
            Err(error) => return Err(error.into()),
        }
    }
}

async fn album_files(
    api: &Api,
    album: &collections::Collection,
) -> Result<(Vec<files::File>, bool)> {
    let mut files: Vec<files::File> = Vec::new();
    let mut incomplete = false;
    let mut since = 0;
    loop {
        let page = public::files_diff(api, album.id, since).await?;
        for remote in &page.files {
            files.retain(|file| file.id != remote.id);
            if remote.is_deleted() {
                continue;
            }
            match files::decrypt(remote, &album.key)
                .and_then(|(key, documents)| files::interpret(remote, &key, &documents, 0))
            {
                Ok(file) => files.push(file),
                Err(error) => {
                    eprintln!("file {}: {error:#}", remote.id);
                    incomplete = true;
                }
            }
        }
        if !page.has_more {
            break;
        }
        since = page.cursor;
    }
    files.sort_by_key(|file| file.id);
    Ok((files, incomplete))
}
