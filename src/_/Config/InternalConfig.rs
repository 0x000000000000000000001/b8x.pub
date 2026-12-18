pub struct DbSubConfig {
    pub host: String,
    pub direct_host: String,
    pub port: i64,
    pub database: String,
    pub user: String,
    pub password: String,
    pub idle_timeout_ms: i64,
}

pub struct DbConfig {
    pub store: DbSubConfig,
    pub store_lock: DbSubConfig,
    pub edge: DbSubConfig,
}

pub struct MqConfig {
    pub host: String,
    pub port: i64,
    pub user: String,
    pub password: String,
}

pub struct MailFromEmail {
    pub transaction: String,
    pub bug: String,
    pub newsletter: String,
}

pub struct MailFrom {
    pub name: String,
    pub email: MailFromEmail,
}

pub struct MailTo {
    pub bug: String,
}

pub struct MailConfig {
    pub from: MailFrom,
    pub to: MailTo,
}

pub struct SesConfig {
    pub region: String,
    pub access_key_id: String,
    pub secret_access_key: String,
}

pub struct S3Config {
    pub region: String,
    pub bucket: String,
    pub access_key_id: String,
    pub secret_access_key: String,
    pub url_base: String,
}

pub struct AwsConfig {
    pub ses: SesConfig,
    pub s3: S3Config,
}

pub struct AwsIam {
    pub access_key_id: String,
    pub secret_access_key: String,
}

pub struct SendyConfig {
    pub license_key: String,
    pub aws_iam: AwsIam,
    pub user: String,
    pub password: String,
    pub api_key: String,
    pub brand_id: String,
    pub list_id: String,
    pub host: String,
}

pub struct AuthConfig {
    pub paseto_local_key: String,
}

pub struct HelloAssoConfig {
    pub client_id: String,
    pub client_secret: String,
    pub webhook_secret: String,
}

pub struct MailchimpConfig {
    pub api_key: String,
    pub master_draft_id: String,
    pub server_prefix: String,
}

pub struct RawInternalConfig {
    pub name: String,
    pub db: DbConfig,
    pub mq: MqConfig,
    pub mail: MailConfig,
    pub aws: AwsConfig,
    pub sendy: SendyConfig,
    pub auth: AuthConfig,
    pub hello_asso: HelloAssoConfig,
    pub mailchimp: MailchimpConfig,
}

fn env(name: &str) -> String {
    std::env::var(name).unwrap_or_default()
}

fn env_int(name: &str, fallback: i64) -> i64 {
    let input = std::env::var(name).unwrap_or_default();
    if input.is_empty() {
        fallback
    } else {
        input
            .parse()
            .unwrap_or_else(|_| panic!("Invalid integer configuration: {name}"))
    }
}

fn db(host: &str, database: &str, idle: i64) -> DbSubConfig {
    DbSubConfig {
        host: env(host),
        direct_host: env("POSTGRES_HOST"),
        port: env_int("POSTGRES_PORT", 0),
        database: env(database),
        user: env("POSTGRES_USER"),
        password: env("POSTGRES_PASSWORD"),
        idle_timeout_ms: env_int("POSTGRES_IDLE_TIMEOUT_MS", idle),
    }
}

pub fn _config() -> RawInternalConfig {
    // APP_NAME follows the existing Go FFI; timeout defaults follow the JS template.
    RawInternalConfig {
        name: env("APP_NAME"),
        db: DbConfig {
            store: db("POSTGRES_HOST_STORE", "POSTGRES_DB_STORE", 30000),
            store_lock: db("POSTGRES_HOST_STORE_LOCK", "POSTGRES_DB_STORE", 2000),
            edge: db("POSTGRES_HOST_EDGE", "POSTGRES_DB_EDGE", 30000),
        },
        mq: MqConfig {
            host: env("RABBITMQ_HOST"),
            port: env_int("RABBITMQ_PORT", 0),
            user: env("RABBITMQ_USER"),
            password: env("RABBITMQ_PASS"),
        },
        mail: MailConfig {
            from: MailFrom {
                name: env("MAIL_FROM_NAME"),
                email: MailFromEmail {
                    transaction: env("MAIL_FROM_TRANSACTION_EMAIL"),
                    bug: env("MAIL_FROM_BUG_EMAIL"),
                    newsletter: env("MAIL_FROM_NEWSLETTER_EMAIL"),
                },
            },
            to: MailTo {
                bug: env("MAIL_TO_BUG_EMAIL"),
            },
        },
        aws: AwsConfig {
            ses: SesConfig {
                region: env("AWS_REGION"),
                access_key_id: env("SES_ACCESS_KEY"),
                secret_access_key: env("SES_SECRET_ACCESS_KEY"),
            },
            s3: S3Config {
                region: env("AWS_REGION"),
                bucket: env("S3_BUCKET"),
                access_key_id: env("S3_ACCESS_KEY"),
                secret_access_key: env("S3_SECRET_ACCESS_KEY"),
                url_base: env("S3_URL_BASE"),
            },
        },
        sendy: SendyConfig {
            license_key: env("SENDY_LICENSE_KEY"),
            aws_iam: AwsIam {
                access_key_id: env("SENDY_AWS_IAM_KEY"),
                secret_access_key: env("SENDY_AWS_IAM_SECRET"),
            },
            user: env("SENDY_USER"),
            password: env("SENDY_PASSWORD"),
            api_key: env("SENDY_API_KEY"),
            brand_id: env("SENDY_BRAND_ID"),
            list_id: env("SENDY_LIST_ID"),
            host: env("NEWS_DNS_LEVEL_3_GTE"),
        },
        auth: AuthConfig {
            paseto_local_key: env("AUTH_PASETO_LOCAL_KEY"),
        },
        hello_asso: HelloAssoConfig {
            client_id: env("HELLOASSO_CLIENT_ID"),
            client_secret: env("HELLOASSO_CLIENT_SECRET"),
            webhook_secret: env("HELLOASSO_WEBHOOK_SECRET"),
        },
        mailchimp: MailchimpConfig {
            api_key: env("MAILCHIMP_API_KEY"),
            master_draft_id: env("MAILCHIMP_MASTER_DRAFT_ID"),
            server_prefix: env("MAILCHIMP_SERVER_PREFIX"),
        },
    }
}
