//! Hands the entries to NOAH, the program on the same computer that sums them up. NOAH writes its address
//! and a password into a file that only this Windows user can read; the page never sees either.

use serde_json::Value;
use std::path::Path;
use std::time::Duration;
use tauri::{AppHandle, Manager, Url};

/// More than NOAH would take.
const LARGEST: usize = 32 * 1024 * 1024;

/// NOAH's address for the entries, and its password.
fn door(file: &str) -> Option<(Url, String)> {
    let file: Value = serde_json::from_str(file).ok()?;
    let url = Url::parse(&format!("{}/money", file["url"].as_str()?)).ok()?;
    // Whatever the file says, nothing leaves this computer.
    let here = url.scheme() == "http" && url.host_str() == Some("127.0.0.1");
    here.then(|| Some((url, file["token"].as_str()?.to_string())))?
}

/// True when NOAH took it, false when it is not open, too old or did not want it.
async fn hand_over(data: &Path, text: String) -> Option<()> {
    let file = std::fs::read_to_string(data.join("app.noah.hub/service.json")).ok()?;
    let (url, token) = door(&file).filter(|_| text.len() <= LARGEST)?;
    let http = reqwest::Client::builder()
        .no_proxy()
        .redirect(reqwest::redirect::Policy::none())
        .connect_timeout(Duration::from_secs(2))
        .timeout(Duration::from_secs(20))
        .build()
        .ok()?;
    let answer = http
        .put(url)
        .bearer_auth(token)
        .body(text)
        .send()
        .await
        .ok()?;
    answer.status().is_success().then_some(())
}

/// The only thing the page can ask of this program. It learns nothing but whether NOAH took the text.
#[tauri::command]
pub async fn send_to_noah(app: AppHandle, text: String) -> bool {
    match app.path().local_data_dir() {
        Ok(data) => hand_over(&data, text).await.is_some(),
        Err(_) => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{BufRead, BufReader, Read, Write};
    use std::net::TcpListener;

    #[test]
    fn only_this_computer_is_written_to() {
        let at = |url: &str| {
            door(&format!(r#"{{"url":"{url}","token":"t"}}"#)).map(|(url, _)| url.to_string())
        };
        assert_eq!(
            at("http://127.0.0.1:5/v1"),
            Some("http://127.0.0.1:5/v1/money".into())
        );
        for other in [
            "http://example.com/v1",
            "https://127.0.0.1:5/v1",
            "http://127.0.0.1.example.com/v1",
            "x",
        ] {
            assert_eq!(at(other), None, "{other}");
        }
        assert_eq!(door("{}"), None);
    }

    #[test]
    fn noah_gets_the_text_with_its_password() {
        let data = std::env::temp_dir().join(format!("keeptang-noah-{}", std::process::id()));
        let folder = data.join("app.noah.hub");
        let hand =
            |text: &str| tauri::async_runtime::block_on(hand_over(&data, text.into())).is_some();
        assert!(!hand("no NOAH"));

        let noah = TcpListener::bind("127.0.0.1:0").unwrap();
        std::fs::create_dir_all(&folder).unwrap();
        let file = format!(
            r#"{{"url":"http://{}/v1","token":"secret"}}"#,
            noah.local_addr().unwrap()
        );
        std::fs::write(folder.join("service.json"), file).unwrap();
        let served = std::thread::spawn(move || {
            let mut asked = Vec::new();
            for status in ["204 No Content", "400 Bad Request"] {
                let (stream, _) = noah.accept().unwrap();
                let mut reader = BufReader::new(stream);
                let (mut head, mut length) = (String::new(), 0);
                loop {
                    let mut line = String::new();
                    reader.read_line(&mut line).unwrap();
                    if line == "\r\n" {
                        break;
                    }
                    let line = line.to_lowercase();
                    if let Some(number) = line.strip_prefix("content-length:") {
                        length = number.trim().parse().unwrap();
                    }
                    head += &line;
                }
                let mut body = vec![0; length];
                reader.read_exact(&mut body).unwrap();
                asked.push((head, String::from_utf8(body).unwrap()));
                let answer =
                    format!("HTTP/1.1 {status}\r\ncontent-length: 0\r\nconnection: close\r\n\r\n");
                reader.get_mut().write_all(answer.as_bytes()).unwrap();
            }
            asked
        });
        let (taken, refused) = (hand("ข้าว"), hand("other"));
        std::fs::remove_dir_all(&data).unwrap();
        let asked = served.join().unwrap();
        assert!(taken && !refused);
        assert!(
            asked[0].0.starts_with("put /v1/money ")
                && asked[0].0.contains("authorization: bearer secret")
        );
        assert_eq!(asked[0].1, "ข้าว");
    }
}
