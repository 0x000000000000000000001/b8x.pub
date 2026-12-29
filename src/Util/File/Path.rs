pub fn _rootDirAbsolutePath() -> String {
    // Like the JS module URL, generated-crate metadata is independent of cwd.
    // Supports both standalone Rust profile exports (run/bak/rust/output) and octopurs builds (.octopurs).
    let manifest = env!("CARGO_MANIFEST_DIR");
    if let Some((root, _)) = manifest.split_once("/run/bak/rust/output/") {
        return format!("{root}/");
    }
    if let Some((root, _)) = manifest.split_once("/.octopurs/") {
        return format!("{root}/");
    }
    let cwd = std::env::current_dir()
        .map(|p| p.to_string_lossy().into_owned())
        .unwrap_or_else(|_| "/".to_string());
    format!("{}/", cwd.trim_end_matches('/'))
}
