//! GMTPC ToolKit Core — Rust CLI Download Engine
//! Gọi từ Flutter qua Process: gmtp_downloader <url> <dest> <segments>
//! In tiến độ JSON lên stdout mỗi khoảng thời gian.

use serde::Serialize;
use std::io::{Read, Seek, SeekFrom, Write};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

#[derive(Serialize, Clone, Copy)]
struct ProgressEvent {
    event: &'static str,
    bytes_done: i64,
    total_bytes: i64,
    speed_bps: f64,
    segment_count: i32,
    active_segments: i32,
    overall_percent: i32,
}

fn emit(p: &ProgressEvent) {
    let line = serde_json::to_string(p).unwrap();
    println!("{}", line);
    let _ = std::io::stdout().flush();
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() < 4 {
        eprintln!("Usage: gmtp_downloader <url> <dest> <segments>");
        std::process::exit(1);
    }
    let url = &args[1];
    let dest = &args[2];
    let segments: i32 = args[3].parse().unwrap_or(1);

    let cancelled = Arc::new(AtomicBool::new(false));
    let cancelled_clone = cancelled.clone();

    // Ctrl-C handler để hủy an toàn
    ctrlc::set_handler(move || {
        cancelled_clone.store(true, Ordering::SeqCst);
    })
    .ok();

    let client = reqwest::blocking::Client::builder()
        .user_agent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
        .build();

    let client = match client {
        Ok(c) => c,
        Err(e) => {
            eprintln!("{}", e);
            std::process::exit(1);
        }
    };

    // Probe HEAD
    let head_resp = client.head(url).send();
    let (total_size, supports_range) = match head_resp {
        Ok(resp) => {
            let size = resp
                .headers()
                .get(reqwest::header::CONTENT_LENGTH)
                .and_then(|v| v.to_str().ok())
                .and_then(|v| v.parse::<u64>().ok())
                .unwrap_or(0);
            let range = resp
                .headers()
                .get(reqwest::header::ACCEPT_RANGES)
                .and_then(|v| v.to_str().ok())
                == Some("bytes");
            (size, range)
        }
        Err(_) => (0, false),
    };

    if !supports_range || total_size < 5 * 1024 * 1024 {
        download_single(&client, url, dest, total_size, &cancelled);
    } else {
        download_segmented(&client, url, dest, total_size, segments, &cancelled);
    }
}

fn download_single(
    client: &reqwest::blocking::Client,
    url: &str,
    dest: &str,
    total_size: u64,
    cancelled: &Arc<AtomicBool>,
) {
    let mut resp = match client.get(url).send() {
        Ok(r) => r,
        Err(e) => {
            eprintln!("{}", e);
            return;
        }
    };
    let mut file = match std::fs::File::create(dest) {
        Ok(f) => f,
        Err(e) => {
            eprintln!("{}", e);
            return;
        }
    };
    let mut done: i64 = 0;
    let mut last_time = std::time::Instant::now();
    let mut last_bytes: i64 = 0;
    let mut speed: f64 = 0.0;

    loop {
        if cancelled.load(Ordering::SeqCst) {
            return;
        }
        let mut buf = [0u8; 81920];
        let n = match resp.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => n,
            Err(e) => {
                eprintln!("{}", e);
                return;
            }
        };
        let _ = file.write_all(&buf[..n]);
        done += n as i64;

        let now = std::time::Instant::now();
        let elapsed = now.duration_since(last_time).as_secs_f64();
        if elapsed >= 0.25 {
            let raw = (done - last_bytes) as f64 / elapsed;
            speed = if speed == 0.0 { raw } else { 0.25 * raw + 0.75 * speed };
            last_bytes = done;
            last_time = now;
        }

        let pct = if total_size > 0 {
            (done as f64 / total_size as f64 * 100.0) as i32
        } else {
            0
        };
        emit(&ProgressEvent {
            event: "progress",
            bytes_done: done,
            total_bytes: total_size as i64,
            speed_bps: speed,
            segment_count: 1,
            active_segments: 1,
            overall_percent: pct,
        });
    }

    emit(&ProgressEvent {
        event: "done",
        bytes_done: done,
        total_bytes: total_size as i64,
        speed_bps: 0.0,
        segment_count: 1,
        active_segments: 0,
        overall_percent: if total_size > 0 { 100 } else { 0 },
    });
}

fn download_segmented(
    client: &reqwest::blocking::Client,
    url: &str,
    dest: &str,
    total_size: u64,
    segments: i32,
    cancelled: &Arc<AtomicBool>,
) {
    let mut file = match std::fs::File::create(dest) {
        Ok(f) => f,
        Err(e) => {
            eprintln!("{}", e);
            return;
        }
    };
    let _ = file.set_len(total_size);

    let region_size = total_size / segments as u64;
    let mut handles = vec![];

    for i in 0..segments {
        let i_u64 = i as u64;
        let region_start = i_u64 * region_size;
        let region_end = if i == segments - 1 {
            total_size - 1
        } else {
            ((i + 1) as u64 * region_size) - 1
        };
        let dest_path = dest.to_string();
        let url_clone = url.to_string();
        let client_clone = client.clone();
        let cancelled_clone = cancelled.clone();

        handles.push(std::thread::spawn(move || {
            let mut pos = region_start;
            let chunk_size: u64 = 8 * 1024 * 1024;

            while pos <= region_end {
                if cancelled_clone.load(Ordering::SeqCst) {
                    return;
                }
                let end = std::cmp::min(pos + chunk_size - 1, region_end);
                let resp = client_clone
                    .get(&url_clone)
                    .header(reqwest::header::RANGE, format!("bytes={}-{}", pos, end))
                    .send();
                match resp {
                    Ok(r) => {
                        if !r.status().is_success() {
                            return;
                        }
                        let bytes = match r.bytes() {
                            Ok(b) => b,
                            Err(_) => return,
                        };
                        if bytes.is_empty() {
                            return;
                        }
                        match std::fs::OpenOptions::new()
                            .write(true)
                            .open(&dest_path)
                        {
                            Ok(mut f) => {
                                let _ = f.seek(SeekFrom::Start(pos));
                                let _ = f.write_all(&bytes);
                            }
                            Err(_) => return,
                        }
                        pos += bytes.len() as u64;
                    }
                    Err(_) => return,
                }
            }
        }));
    }

    for h in handles {
        let _ = h.join();
    }

    emit(&ProgressEvent {
        event: "done",
        bytes_done: total_size as i64,
        total_bytes: total_size as i64,
        speed_bps: 0.0,
        segment_count: segments,
        active_segments: 0,
        overall_percent: 100,
    });
}
