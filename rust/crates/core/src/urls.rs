use url::Url;

pub const PRODUCTION_API_ORIGIN: &str = "https://api.ente.com";

#[derive(thiserror::Error, Debug)]
pub enum Error {
    #[error("invalid API host")]
    Invalid(#[source] url::ParseError),
    #[error("host must be an HTTP or HTTPS origin")]
    Scheme,
    #[error("host must not contain credentials")]
    Credentials,
}

// `origin` must be an origin. Preserving path prefixes is a best-effort
// convenience for self-hosters.
pub(crate) fn api_url(origin: &str, path: &str) -> String {
    format!(
        "{}/{}",
        origin.trim_end_matches('/'),
        path.trim_start_matches('/')
    )
}

pub fn normalize_api_origin(host: &str) -> Result<String, Error> {
    let host = host.trim();
    let input = if host.contains("://") {
        host.to_owned()
    } else {
        format!("https://{host}")
    };
    let mut url = Url::parse(&input).map_err(Error::Invalid)?;
    if !host.contains("://")
        && url.host_str().is_some_and(|h| {
            h == "localhost"
                || h.trim_matches(['[', ']'])
                    .parse::<std::net::IpAddr>()
                    .is_ok_and(|ip| ip.is_loopback())
        })
    {
        url.set_scheme("http").map_err(|()| Error::Scheme)?;
    }
    if !matches!(url.scheme(), "http" | "https") || url.host_str().is_none() {
        return Err(Error::Scheme);
    }
    if !url.username().is_empty() || url.password().is_some() {
        return Err(Error::Credentials);
    }
    Ok(format!(
        "{}{}",
        url.origin().ascii_serialization(),
        url.path().trim_end_matches('/')
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalizes_schemes_hosts_and_paths() {
        for (host, expected) in [
            ("api.example.org", "https://api.example.org"),
            (" https://api.example.org/ ", "https://api.example.org"),
            (
                "HTTPS://API.Example.org:8443",
                "https://api.example.org:8443",
            ),
            ("localhost:8080", "http://localhost:8080"),
            ("127.0.0.1:8080/", "http://127.0.0.1:8080"),
            ("[::1]:8080", "http://[::1]:8080"),
            ("https://localhost", "https://localhost"),
            ("http://api.example.org", "http://api.example.org"),
            ("https://example.org/ente/", "https://example.org/ente"),
            ("https://example.org/ente?x=1#y", "https://example.org/ente"),
            ("192.168.1.10:8080", "https://192.168.1.10:8080"),
        ] {
            assert_eq!(normalize_api_origin(host).unwrap(), expected, "{host}");
        }
    }

    #[test]
    fn rejects_unusable_hosts() {
        for host in ["", "https://", "https://["] {
            assert!(
                matches!(normalize_api_origin(host), Err(Error::Invalid(_))),
                "{host}"
            );
        }
        for host in ["ftp://example.org", "file:///tmp"] {
            assert!(
                matches!(normalize_api_origin(host), Err(Error::Scheme)),
                "{host}"
            );
        }
        for host in ["https://user:pass@example.org", "user@example.org"] {
            assert!(
                matches!(normalize_api_origin(host), Err(Error::Credentials)),
                "{host}"
            );
        }
    }
}
