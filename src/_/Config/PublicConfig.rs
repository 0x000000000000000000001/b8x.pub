pub struct ApiConfig {
    pub host: String,
    pub port: String,
    pub scheme: String,
}

pub struct UiDnsLevel2 {
    pub a: String,
    pub b: String,
}

pub struct UiDns {
    pub level1: String,
    pub level2: UiDnsLevel2,
}

pub struct UiConfig {
    pub host: String,
    pub dns: UiDns,
    pub legacy_host: String,
    pub app_id: String,
}

pub struct ObjectStorageConfig {
    pub url_base: String,
    pub public_path_base: String,
}

pub struct RawPublicConfig {
    pub env: String,
    pub version: String,
    pub api: ApiConfig,
    pub ui: UiConfig,
    pub object_storage: ObjectStorageConfig,
}

fn env(key: &str) -> String {
    std::env::var(key).unwrap_or_default()
}

pub fn _publicConfig() -> RawPublicConfig {
    RawPublicConfig {
        env: env("ENV"),
        version: env("GIT_COMMIT"),
        api: ApiConfig {
            host: env("API_DNS_LEVEL_3_GTE"),
            port: String::new(),
            scheme: String::new(),
        },
        ui: UiConfig {
            host: env("DNS_LEVEL_2_GTE"),
            dns: UiDns {
                level1: env("DNS_LEVEL_1"),
                level2: UiDnsLevel2 {
                    a: env("DNS_LEVEL_2_a"),
                    b: env("DNS_LEVEL_2_b"),
                },
            },
            legacy_host: env("LEGACY_DNS_LEVEL_2_GTE"),
            app_id: env("UI_APP_ID"),
        },
        object_storage: ObjectStorageConfig {
            url_base: env("S3_URL_BASE"),
            public_path_base: String::new(),
        },
    }
}
