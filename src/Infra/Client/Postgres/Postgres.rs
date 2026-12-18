use deadpool_postgres::{Manager, Object, Pool, PoolError, Runtime};
use futures_util::TryStreamExt;
use serde_json::{Map as JsonMap, Value as JsonValue};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio_postgres::{
    error::SqlState,
    types::{Format, FromSql, IsNull, Kind, ToSql, Type},
    Client as PgClient, NoTls,
};

const PG_POOL_LIMIT: usize = 100;

pub enum Handle {
    Pool(Pool),
    Dedicated(Mutex<Option<Arc<Object>>>),
}

pub fn _createConnectionPoolHandle(
    host: &str,
    port: i64,
    database: &str,
    user: &str,
    password: &str,
    _idle: i64,
) -> Handle {
    let mut config = tokio_postgres::Config::new();
    config
        .host(host)
        .port(u16::try_from(port).expect("PostgreSQL port must fit u16"))
        .dbname(database)
        .user(user)
        .password(password);
    let pool = Pool::builder(Manager::new(config, NoTls))
        .max_size(PG_POOL_LIMIT)
        .runtime(Runtime::Tokio1)
        .build()
        .expect("Failed to create PostgreSQL pool");
    Handle::Pool(pool)
}

pub async fn _query(
    encode_json: impl Fn(JsonValue) -> String + Send,
    handle: &Handle,
    sql: &str,
    params: &[Option<JsonValue>],
) -> Result<Vec<JsonValue>, String> {
    let encoded = encode_params(&encode_json, params);
    Ok(pg_execute(handle, sql, &encoded, false).await?.0)
}

pub async fn _queryCount(
    encode_json: impl Fn(JsonValue) -> String + Send,
    handle: &Handle,
    sql: &str,
    params: &[Option<JsonValue>],
) -> Result<i64, String> {
    let encoded = encode_params(&encode_json, params);
    Ok(pg_execute(handle, sql, &encoded, true).await?.1)
}

pub fn _escapeIdentifier(identifier: &str) -> String {
    format!("\"{}\"", identifier.replace('"', "\"\""))
}

pub async fn _dedicate(handle: &Handle) -> Result<Handle, String> {
    match handle {
        Handle::Pool(pool) => {
            let client = pool.get().await.map_err(pg_pool_error)?;
            Ok(Handle::Dedicated(Mutex::new(Some(Arc::new(client)))))
        }
        _ => Err("Expected a connection pool".to_owned()),
    }
}

pub fn _release(handle: &Handle) -> Result<(), String> {
    match handle {
        Handle::Dedicated(slot) => slot
            .lock()
            .unwrap()
            .take()
            .map(|_| ())
            .ok_or_else(|| "Client already released".to_owned()),
        _ => Err("Expected a dedicated connection".to_owned()),
    }
}

pub async fn _closeHandle(handle: &Handle) -> Result<(), String> {
    match handle {
        Handle::Pool(pool) => {
            if pool.is_closed() {
                return Err("Called end on pool more than once".to_owned());
            }
            pool.close();
            while pool.status().size > 0 {
                tokio::time::sleep(Duration::from_millis(1)).await;
            }
            Ok(())
        }
        _ => Err("Expected a connection pool".to_owned()),
    }
}

// ---------------------------------------------------------------------------
// Dynamic Foreign <-> SQL codec (legacy JS / node-pg compatibility layer)
//
// Everything below exists only so b8x can keep multiple FFI backends
// (.js, .go, .php, .rs) side by side against the exact same unchanged
// Postgres.purs (`Array Foreign` / node-pg contract) as a multi-target
// PureScript universality demo. That is never a constraint in a real project:
// a Rust-targeted project using typed records/structs would only need the
// idiomatic FFI surface above.
// ---------------------------------------------------------------------------

type PgDecodeError = Box<dyn std::error::Error + Send + Sync>;

enum ClientRef {
    Pool(Object),
    Dedicated(Arc<Object>),
}

impl std::ops::Deref for ClientRef {
    type Target = PgClient;
    fn deref(&self) -> &PgClient {
        match self {
            Self::Pool(client) => client,
            Self::Dedicated(client) => client,
        }
    }
}

fn pg_error(err: tokio_postgres::Error) -> String {
    err.as_db_error()
        .map(|e| e.message().to_owned())
        .unwrap_or_else(|| err.to_string())
}

fn pg_pool_error(err: PoolError) -> String {
    match err {
        PoolError::Backend(e) => pg_error(e),
        other => other.to_string(),
    }
}

async fn pg_checkout(handle: &Handle) -> Result<ClientRef, String> {
    match handle {
        Handle::Pool(pool) => pool.get().await.map(ClientRef::Pool).map_err(pg_pool_error),
        Handle::Dedicated(slot) => slot
            .lock()
            .unwrap()
            .clone()
            .map(ClientRef::Dedicated)
            .ok_or_else(|| "Client was released".to_owned()),
    }
}

fn is_multi_command_error(err: &tokio_postgres::Error) -> bool {
    err.code() == Some(&SqlState::SYNTAX_ERROR)
        && err
            .as_db_error()
            .is_some_and(|e| e.message().contains("multiple commands"))
}

async fn pg_execute(
    handle: &Handle,
    sql: &str,
    params: &[PgParam],
    count_only: bool,
) -> Result<(Vec<JsonValue>, i64), String> {
    let client = pg_checkout(handle).await?;
    let stream = match client.query_raw(sql, params.iter()).await {
        Ok(stream) => stream,
        Err(err) if params.is_empty() && is_multi_command_error(&err) => {
            client.batch_execute(sql).await.map_err(pg_error)?;
            return Ok((Vec::new(), 0));
        }
        Err(err) => return Err(pg_error(err)),
    };
    let mut stream = std::pin::pin!(stream);
    let mut rows = Vec::new();
    while let Some(row) = stream.try_next().await.map_err(pg_error)? {
        if !count_only {
            let mut map = JsonMap::with_capacity(row.columns().len());
            for (index, column) in row.columns().iter().enumerate() {
                let cell = row.try_get::<_, PgCell>(index).map_err(pg_error)?;
                map.insert(column.name().to_owned(), cell.0);
            }
            rows.push(JsonValue::Object(map));
        }
    }
    Ok((rows, stream.rows_affected().unwrap_or(0) as i64))
}

#[derive(Debug)]
struct PgParam(Option<String>);

impl ToSql for PgParam {
    fn to_sql(&self, _: &Type, out: &mut bytes::BytesMut) -> Result<IsNull, PgDecodeError> {
        match &self.0 {
            None => Ok(IsNull::Yes),
            Some(value) => {
                out.extend_from_slice(value.as_bytes());
                Ok(IsNull::No)
            }
        }
    }

    fn accepts(_: &Type) -> bool {
        true
    }

    fn encode_format(&self, _: &Type) -> Format {
        Format::Text
    }

    tokio_postgres::types::to_sql_checked!();
}

fn encode_params(
    encode_json: &impl Fn(JsonValue) -> String,
    params: &[Option<JsonValue>],
) -> Vec<PgParam> {
    params
        .iter()
        .map(|value| PgParam(value.as_ref().and_then(|v| pg_param(encode_json, v))))
        .collect()
}

fn pg_param(encode_json: &impl Fn(JsonValue) -> String, value: &JsonValue) -> Option<String> {
    match value {
        JsonValue::Null => None,
        JsonValue::String(s) => Some(s.clone()),
        JsonValue::Array(values) => {
            let parts: Vec<String> = values
                .iter()
                .map(|v| match pg_param(encode_json, v) {
                    None => "NULL".to_owned(),
                    Some(s) if v.is_array() => s,
                    Some(s) => format!("\"{}\"", s.replace('\\', "\\\\").replace('"', "\\\"")),
                })
                .collect();
            Some(format!("{{{}}}", parts.join(",")))
        }
        other => Some(encode_json(other.clone())),
    }
}

struct PgCell(JsonValue);

impl<'a> FromSql<'a> for PgCell {
    fn accepts(_: &Type) -> bool {
        true
    }

    fn from_sql_null(_: &Type) -> Result<Self, PgDecodeError> {
        Ok(Self(JsonValue::Null))
    }

    fn from_sql(ty: &Type, raw: &'a [u8]) -> Result<Self, PgDecodeError> {
        Ok(Self(pg_decode(ty, raw)?))
    }
}

fn pg_decode(ty: &Type, raw: &[u8]) -> Result<JsonValue, PgDecodeError> {
    match ty.kind() {
        Kind::Domain(inner) => return pg_decode(inner, raw),
        Kind::Array(inner) => return pg_array(inner, raw),
        Kind::Enum(_) => return Ok(JsonValue::String(std::str::from_utf8(raw)?.to_owned())),
        _ => {}
    }
    Ok(match ty.oid() {
        16 => JsonValue::Bool(raw == [1]),
        21 => JsonValue::Number(i16::from_be_bytes(raw.try_into()?).into()),
        23 => JsonValue::Number(i32::from_be_bytes(raw.try_into()?).into()),
        26 => JsonValue::Number(u32::from_be_bytes(raw.try_into()?).into()),
        20 => JsonValue::String(i64::from_be_bytes(raw.try_into()?).to_string()),
        700 => serde_json::Number::from_f64(f32::from_be_bytes(raw.try_into()?) as f64)
            .map_or(JsonValue::Null, JsonValue::Number),
        701 => serde_json::Number::from_f64(f64::from_be_bytes(raw.try_into()?))
            .map_or(JsonValue::Null, JsonValue::Number),
        1700 => JsonValue::String(pg_numeric(raw)?),
        114 => serde_json::from_slice(raw)?,
        3802 if raw.first() == Some(&1) => serde_json::from_slice(&raw[1..])?,
        25 | 1043 | 1042 | 19 | 18 | 142 | 705 | 2278 | 4072 => {
            JsonValue::String(std::str::from_utf8(raw)?.to_owned())
        }
        2950 if raw.len() == 16 => {
            let h: String = raw.iter().map(|b| format!("{b:02x}")).collect();
            JsonValue::String(format!(
                "{}-{}-{}-{}-{}",
                &h[..8], &h[8..12], &h[12..16], &h[16..20], &h[20..]
            ))
        }
        _ => return Err(format!("Unsupported PostgreSQL type {} (OID {})", ty.name(), ty.oid()).into()),
    })
}

fn pg_numeric(bytes: &[u8]) -> Result<String, PgDecodeError> {
    if bytes.len() < 8 {
        return Err("Invalid numeric header".into());
    }
    let count = i16::from_be_bytes(bytes[0..2].try_into()?) as usize;
    let weight = i16::from_be_bytes(bytes[2..4].try_into()?) as i32;
    let sign = u16::from_be_bytes(bytes[4..6].try_into()?);
    let scale = u16::from_be_bytes(bytes[6..8].try_into()?) as usize;
    match sign {
        0xc000 => return Ok("NaN".to_owned()),
        0xd000 => return Ok("Infinity".to_owned()),
        0xf000 => return Ok("-Infinity".to_owned()),
        0 | 0x4000 => {}
        _ => return Err("Invalid numeric sign".into()),
    }
    if bytes.len() != 8 + count * 2 {
        return Err("Invalid numeric digits".into());
    }
    let digits: Vec<u16> = bytes[8..]
        .chunks_exact(2)
        .map(|b| u16::from_be_bytes([b[0], b[1]]))
        .collect();
    if digits.iter().any(|&d| d >= 10000) {
        return Err("Invalid numeric digit".into());
    }
    let digit = |i: i32| if i < 0 { 0 } else { digits.get(i as usize).copied().unwrap_or(0) };
    let mut out = if sign == 0x4000 { "-".to_owned() } else { String::new() };
    if weight < 0 {
        out.push('0');
    } else {
        for i in 0..=weight {
            let d = digit(i);
            out.push_str(&if i == 0 { d.to_string() } else { format!("{d:04}") });
        }
    }
    if scale > 0 {
        let mut frac = String::new();
        for i in 0..scale.div_ceil(4) {
            frac.push_str(&format!("{:04}", digit(weight + 1 + i as i32)));
        }
        frac.truncate(scale);
        out.push('.');
        out.push_str(&frac);
    }
    Ok(out)
}

fn pg_array(inner: &Type, mut bytes: &[u8]) -> Result<JsonValue, PgDecodeError> {
    fn read_i32(b: &mut &[u8]) -> Result<i32, PgDecodeError> {
        if b.len() < 4 {
            return Err("Invalid array data".into());
        }
        let v = i32::from_be_bytes(b[..4].try_into()?);
        *b = &b[4..];
        Ok(v)
    }

    fn read_dim(inner: &Type, dims: &[usize], b: &mut &[u8]) -> Result<JsonValue, PgDecodeError> {
        let mut out = Vec::with_capacity(dims[0]);
        for _ in 0..dims[0] {
            out.push(if dims.len() > 1 {
                read_dim(inner, &dims[1..], b)?
            } else {
                let len = read_i32(b)?;
                if len == -1 {
                    JsonValue::Null
                } else if len < 0 || len as usize > b.len() {
                    return Err("Invalid array element".into());
                } else {
                    let val = pg_decode(inner, &b[..len as usize])?;
                    *b = &b[len as usize..];
                    val
                }
            });
        }
        Ok(JsonValue::Array(out))
    }

    let ndims = read_i32(&mut bytes)?;
    if !(0..=6).contains(&ndims) {
        return Err("Invalid array dimensions".into());
    }
    let _has_nulls = read_i32(&mut bytes)?;
    let _elem_oid = read_i32(&mut bytes)?;
    let mut dims = Vec::with_capacity(ndims as usize);
    for _ in 0..ndims {
        let len = read_i32(&mut bytes)?;
        if len < 0 {
            return Err("Invalid array length".into());
        }
        dims.push(len as usize);
        let _lower_bound = read_i32(&mut bytes)?;
    }
    let val = if dims.is_empty() {
        JsonValue::Array(Vec::new())
    } else {
        read_dim(inner, &dims, &mut bytes)?
    };
    if !bytes.is_empty() {
        return Err("Trailing array data".into());
    }
    Ok(val)
}
