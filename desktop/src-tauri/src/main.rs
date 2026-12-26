#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
//! KeepTang for Windows: a window around the web app, which the program carries with it.
//!
//! The page loads Google's Firebase scripts, so it gets next to nothing from this program: there is no
//! capability file, it cannot leave its own address, and the one command it can call only hands a text to
//! NOAH and says whether it was taken.

mod noah;

use noah_kit::selfupdate::{self, After, SelfUpdate};
use noah_kit::window;
use tauri::{Manager, Url, WebviewUrl, WebviewWindowBuilder, WindowEvent};

/// Whether the window may go to `url`: only the app itself.
fn is_ours(url: &Url) -> bool {
    match url.scheme() {
        "http" => url.host_str() == Some("tauri.localhost"),
        "tauri" => url.host_str() == Some("localhost"),
        _ => false,
    }
}

fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, _, _| {
            if let Some(window) = app.get_webview_window("main") {
                let _ = window.unminimize();
                let _ = window.set_focus();
            }
        }))
        .plugin(tauri_plugin_updater::Builder::new().build())
        .manage(SelfUpdate::default())
        .invoke_handler(tauri::generate_handler![noah::send_to_noah])
        .setup(|app| {
            window::open(|| {
                WebviewWindowBuilder::new(app, "main", WebviewUrl::default())
                    .title("KeepTang")
                    .inner_size(480.0, 860.0)
                    .min_inner_size(380.0, 560.0)
                    .center()
                    .on_navigation(is_ours)
                    .build()
            })?;
            selfupdate::watch(app.handle(), |_| true);
            Ok(())
        })
        .on_window_event(|window, event| {
            if matches!(event, WindowEvent::Destroyed) {
                let app = window.app_handle();
                (app.state::<SelfUpdate>()).install_quietly(app, After::Quit);
            }
        })
        .run(tauri::generate_context!())
        .expect("KeepTang could not start");
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_window_stays_in_the_app() {
        let ours = |url: &str| is_ours(&Url::parse(url).unwrap());
        assert!(ours("http://tauri.localhost/") && ours("tauri://localhost/index.html"));
        for other in [
            "https://example.com/",
            "http://localhost/",
            "http://tauri.localhost.example.com/",
            "file:///c:/x.html",
            "data:text/html,x",
        ] {
            assert!(!ours(other), "{other}");
        }
    }
}
