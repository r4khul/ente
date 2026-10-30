mod code;
mod output;
pub mod replica;

use std::{
    fs,
    io::{self, IsTerminal, Write},
    path::{Path, PathBuf},
};

use anyhow::{Context, Result, bail, ensure};
use ente_auth::{backup, google_auth};
use serde_json::json;
use zeroize::Zeroizing;

use crate::{
    api,
    args::{App, AuthCommand, AuthExportArgs, DecodeCommand, Options},
    db, home, password, read_input,
};
use output::Destination;

const MAX_MIGRATION_LINK_BYTES: usize = 1 << 20;

pub async fn run(command: AuthCommand, selected: Option<&str>, options: &Options) -> Result<()> {
    match command {
        AuthCommand::Api(args) => api::run(App::Auth, args, selected, options).await,
        AuthCommand::Code { command } => code::run(command, selected, options).await,
        AuthCommand::Export(args) => export(args, selected, options).await,
        AuthCommand::Decrypt { input, output } => {
            let destination = Destination::file(output.unwrap_or_else(|| PathBuf::from("-")));
            destination.prepare()?;
            let encrypted =
                fs::read(&input).with_context(|| format!("cannot read {}", input.display()))?;
            let password = password::read("Export password", false, options)?;
            let plaintext = backup::decrypt(&encrypted, &password)
                .with_context(|| format!("cannot decrypt {}", input.display()))?;
            if let Some(path) = destination.publish(&plaintext)? {
                crate::output::action(
                    options.json,
                    &json!({"output": path.to_string_lossy()}),
                    &format!("Decrypted to {}.", path.display()),
                )?;
            }
            Ok(())
        }
        AuthCommand::Decode {
            command: DecodeCommand::Google { link, input },
        } => {
            let link = Zeroizing::new(match link {
                Some(link) => link,
                None => {
                    ensure!(
                        input.is_some() || !io::stdin().is_terminal(),
                        "provide LINK, --input PATH|-, or piped stdin"
                    );
                    let bytes = read_input(
                        input.as_deref().unwrap_or(Path::new("-")),
                        (MAX_MIGRATION_LINK_BYTES + 1) as u64,
                    )?;
                    ensure!(
                        bytes.len() <= MAX_MIGRATION_LINK_BYTES,
                        "Google Authenticator export link is too long"
                    );
                    String::from_utf8(bytes.to_vec())
                        .context("Google Authenticator export link must be UTF-8")?
                }
            });
            let mut lines = link.lines().map(str::trim).filter(|line| !line.is_empty());
            let link = lines.next().unwrap_or_default();
            ensure!(
                lines.next().is_none(),
                "input holds several lines; decode one export link at a time"
            );
            let migration = google_auth::parse_migration(link)?;
            if options.json {
                return crate::output::json(&json!({
                    "links": migration.otpauth_uris,
                    "batchId": migration.batch_id,
                    "batchSize": migration.batch_size,
                    "batchIndex": migration.batch_index,
                }));
            }
            let mut stdout = io::stdout().lock();
            for uri in &migration.otpauth_uris {
                writeln!(stdout, "{uri}")?;
            }
            Ok(())
        }
    }
}

async fn export(args: AuthExportArgs, selected: Option<&str>, options: &Options) -> Result<()> {
    let destination = if let Some(path) = args.directory {
        Destination::Directory {
            path,
            extension: if args.plaintext { "txt" } else { "json" },
        }
    } else {
        Destination::file(
            args.output
                .context("export requires DIR or --output PATH|-")?,
        )
    };
    destination.prepare()?;
    let password = if args.plaintext {
        None
    } else {
        Some(password::read("Export password", true, options)?)
    };
    let payload = {
        let (account, home) = home::open_account(selected, !options.offline)?;
        let session = api::session(&account, App::Auth)?;
        let mut db = db::open(&home.path, &account.db_key, !options.offline)?;
        if !options.offline {
            replica::refresh(&mut db, &session).await?;
        }
        replica::read_payload(&db, &session)?
    };
    if payload.failed > 0 {
        let plural = if payload.failed == 1 { "" } else { "s" };
        if !matches!(destination, Destination::Stdout) {
            crate::output::action(
                options.json,
                &json!({"output": null, "codes": 0, "failures": {"total": payload.failed}}),
                &format!(
                    "{} unreadable Auth code{plural}; no new backup was written.",
                    payload.failed
                ),
            )?;
        }
        bail!(
            "{} unreadable Auth code{plural}; no new backup was written (code ID{plural}: {})",
            payload.failed,
            payload.failed_ids.join(", ")
        );
    }
    let artifact = match password {
        Some(password) => Zeroizing::new(backup::encrypt(&payload.bytes, &password)?),
        None => payload.bytes,
    };
    if let Some(path) = destination.publish(&artifact)? {
        crate::output::action(
            options.json,
            &json!({"output": path.to_string_lossy(), "codes": payload.records, "failures": {"total": 0}}),
            &format!(
                "Exported {} code{} to {}.",
                payload.records,
                if payload.records == 1 { "" } else { "s" },
                path.display(),
            ),
        )?;
    }
    Ok(())
}
