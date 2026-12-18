use futures_util::TryStreamExt;
use serde_json::{Map as JsonMap, Value as JsonValue};
use std::future::Future;
use std::pin::Pin;
use std::sync::{
    atomic::{AtomicUsize, Ordering},
    Arc, Mutex,
};
use std::time::{Duration, Instant};
use tokio::sync::{mpsc, oneshot, Notify, OwnedSemaphorePermit, Semaphore};
use tokio_postgres::{
    types::{FromSql, IsNull, ToSql, Type},
    Client as PgClient,
};

type BoxFuture<T> = Pin<Box<dyn Future<Output = T> + Send>>;
type PgResult = Result<Option<JsonValue>, String>;
const PG_POOL_LIMIT: usize = 100;

fn pg_database_error(error: tokio_postgres::Error) -> String {
    error
        .as_db_error()
        .map(|error| error.message().to_owned())
        .unwrap_or_else(|| error.to_string())
}

struct PgPoolState {
    closing: bool,
    idle: Vec<(Instant, PgClient)>,
}

pub struct PgPool {
    config: tokio_postgres::Config,
    idle_timeout: Duration,
    slots: Arc<Semaphore>,
    state: Mutex<PgPoolState>,
    open: AtomicUsize,
    changed: Notify,
}

struct PgLease {
    pool: Arc<PgPool>,
    client: Option<PgClient>,
    _permit: OwnedSemaphorePermit,
}

impl Drop for PgLease {
    fn drop(&mut self) {
        let client = self.client.take().unwrap();
        let mut state = self.pool.state.lock().unwrap();
        if state.closing || client.is_closed() {
            drop(state);
            drop(client);
            return;
        }
        state.idle.push((Instant::now(), client));
        drop(state);
        if !self.pool.idle_timeout.is_zero() {
            let pool = Arc::downgrade(&self.pool);
            let delay = self.pool.idle_timeout;
            tokio::spawn(async move {
                tokio::time::sleep(delay).await;
                if let Some(pool) = pool.upgrade() {
                    pool.expire_idle();
                }
            });
        }
    }
}

impl PgPool {
    fn expire_idle(&self) {
        self.state.lock().unwrap().idle.retain(|(at, client)| {
            !client.is_closed() && (self.idle_timeout.is_zero() || at.elapsed() < self.idle_timeout)
        });
    }

    async fn checkout(self: &Arc<Self>) -> Result<PgLease, String> {
        let permit = self
            .slots
            .clone()
            .acquire_owned()
            .await
            .map_err(|_| "Cannot use a pool after calling end on the pool".to_owned())?;
        self.expire_idle();
        let idle = {
            let mut state = self.state.lock().unwrap();
            if state.closing {
                return Err("Cannot use a pool after calling end on the pool".to_owned());
            }
            state.idle.pop().map(|(_, client)| client)
        };
        let client = match idle {
            Some(client) => client,
            None => {
                let (client, connection) = self
                    .config
                    .connect(tokio_postgres::NoTls)
                    .await
                    .map_err(pg_database_error)?;
                self.open.fetch_add(1, Ordering::AcqRel);
                let pool = self.clone();
                tokio::spawn(async move {
                    // Queries receive their connection errors through the client.
                    // Idle disconnects are deliberately quiet, as in the JS FFI.
                    let _ = connection.await;
                    pool.open.fetch_sub(1, Ordering::AcqRel);
                    pool.changed.notify_one();
                });
                client
            }
        };
        let lease = PgLease {
            pool: self.clone(),
            client: Some(client),
            _permit: permit,
        };
        if self.state.lock().unwrap().closing {
            return Err("Cannot use a pool after calling end on the pool".to_owned());
        }
        Ok(lease)
    }

    fn begin_close(&self) -> Result<(), String> {
        let mut state = self.state.lock().unwrap();
        if state.closing {
            return Err("Called end on pool more than once".to_owned());
        }
        state.closing = true;
        self.slots.close();
        state.idle.clear();
        Ok(())
    }

    async fn finish_close(&self) -> Result<(), String> {
        loop {
            let changed = self.changed.notified();
            // All permits must be returned, including a connect still in flight.
            if self.open.load(Ordering::Acquire) == 0
                && self.slots.available_permits() == PG_POOL_LIMIT
            {
                break;
            }
            tokio::select! { _ = changed => {}, _ = tokio::time::sleep(Duration::from_millis(1)) => {} }
        }
        Ok(())
    }
}

enum PgCommand {
    Query(String, Vec<PgParam>, bool, oneshot::Sender<PgResult>),
    Release(oneshot::Sender<Result<(), String>>),
}

pub struct PgDedicated {
    sender: Mutex<Option<mpsc::UnboundedSender<PgCommand>>>,
}

pub enum Handle {
    Pool(Arc<PgPool>),
    Dedicated(PgDedicated),
}

impl PgDedicated {
    fn query(
        &self,
        sql: String,
        params: Vec<PgParam>,
        count: bool,
    ) -> Result<oneshot::Receiver<PgResult>, String> {
        let (reply, result) = oneshot::channel();
        self.sender
            .lock()
            .unwrap()
            .as_ref()
            .ok_or_else(|| "Client was released".to_owned())?
            .send(PgCommand::Query(sql, params, count, reply))
            .map_err(|_| "Client connection ended".to_owned())?;
        Ok(result)
    }

    fn release(&self) -> Result<oneshot::Receiver<Result<(), String>>, String> {
        let (reply, result) = oneshot::channel();
        self.sender
            .lock()
            .unwrap()
            .take()
            .ok_or_else(|| {
                "Release called on client which has already been released to the pool".to_owned()
            })?
            .send(PgCommand::Release(reply))
            .map_err(|_| "Client connection ended".to_owned())?;
        Ok(result)
    }
}

async fn pg_dedicate(pool: Arc<PgPool>) -> Result<Handle, String> {
    let lease = pool.checkout().await?;
    let (sender, mut receiver) = mpsc::unbounded_channel();
    tokio::spawn(async move {
        while let Some(command) = receiver.recv().await {
            match command {
                PgCommand::Query(sql, params, count, reply) => {
                    let result =
                        pg_query(lease.client.as_ref().unwrap(), &sql, &params, count).await;
                    let _ = reply.send(result);
                }
                PgCommand::Release(reply) => {
                    drop(lease);
                    let _ = reply.send(Ok(()));
                    return;
                }
            }
        }
        drop(lease);
    });
    Ok(Handle::Dedicated(PgDedicated {
        sender: Mutex::new(Some(sender)),
    }))
}

async fn pg_reply<T>(result: Result<oneshot::Receiver<Result<T, String>>, String>) -> Result<T, String> {
    result?
        .await
        .map_err(|_| "Client connection ended before completing its operation".to_owned())?
}

// Parameters use PostgreSQL's text format, never SQL interpolation. This also
// preserves node-pg's array/object conversion without guessing parameter OIDs.
#[derive(Debug)]
struct PgParam(Option<String>);

impl ToSql for PgParam {
    fn to_sql(
        &self,
        _: &Type,
        output: &mut bytes::BytesMut,
    ) -> Result<IsNull, Box<dyn std::error::Error + Send + Sync>> {
        match &self.0 {
            None => Ok(IsNull::Yes),
            Some(value) => {
                output.extend_from_slice(value.as_bytes());
                Ok(IsNull::No)
            }
        }
    }

    fn accepts(_: &Type) -> bool {
        true
    }

    fn encode_format(&self, _: &Type) -> tokio_postgres::types::Format {
        tokio_postgres::types::Format::Text
    }

    tokio_postgres::types::to_sql_checked!();
}

fn pg_format_number(n: &serde_json::Number) -> String {
    if let Some(i) = n.as_i64() {
        i.to_string()
    } else if let Some(u) = n.as_u64() {
        u.to_string()
    } else if let Some(f) = n.as_f64() {
        if f.is_finite() {
            ryu_js::Buffer::new().format_finite(f).to_owned()
        } else {
            "null".to_owned()
        }
    } else {
        n.to_string()
    }
}

fn pg_json(value: &JsonValue) -> String {
    match value {
        JsonValue::Null => "null".to_owned(),
        JsonValue::Bool(v) => v.to_string(),
        JsonValue::Number(v) => pg_format_number(v),
        JsonValue::String(v) => serde_json::to_string(v).unwrap_or_else(|_| "\"\"".to_owned()),
        JsonValue::Array(values) => format!(
            "[{}]",
            values.iter().map(pg_json).collect::<Vec<_>>().join(",")
        ),
        JsonValue::Object(map) => format!(
            "{{{}}}",
            map.iter()
                .map(|(key, value)| format!(
                    "{}:{}",
                    serde_json::to_string(key).unwrap_or_else(|_| "\"\"".to_owned()),
                    pg_json(value)
                ))
                .collect::<Vec<_>>()
                .join(",")
        ),
    }
}

fn pg_param_value(value: &JsonValue) -> Option<String> {
    match value {
        JsonValue::Null => None,
        JsonValue::String(v) => Some(v.clone()),
        JsonValue::Bool(v) => Some(v.to_string()),
        JsonValue::Number(v) => Some(pg_format_number(v)),
        JsonValue::Array(values) => {
            let mut parts = Vec::with_capacity(values.len());
            for value in values {
                parts.push(match pg_param_value(value) {
                    None => "NULL".to_owned(),
                    Some(v) if matches!(value, JsonValue::Array(_)) => v,
                    Some(v) => format!("\"{}\"", v.replace('\\', "\\\\").replace('"', "\\\"")),
                });
            }
            Some(format!("{{{}}}", parts.join(",")))
        }
        JsonValue::Object(_) => Some(pg_json(value)),
    }
}

fn pg_param(value: &Option<JsonValue>) -> Option<String> {
    value.as_ref().and_then(pg_param_value)
}

type PgDecodeError = Box<dyn std::error::Error + Send + Sync>;

fn pg_numeric(bytes: &[u8]) -> Result<String, PgDecodeError> {
    if bytes.len() < 8 {
        return Err("Invalid numeric header".into());
    }
    let count = i16::from_be_bytes(bytes[0..2].try_into()?) as usize;
    let weight = i16::from_be_bytes(bytes[2..4].try_into()?) as i32;
    let sign = u16::from_be_bytes(bytes[4..6].try_into()?);
    let scale = u16::from_be_bytes(bytes[6..8].try_into()?) as usize;
    if let Some(special) = match sign {
        0xc000 => Some("NaN"),
        0xd000 => Some("Infinity"),
        0xf000 => Some("-Infinity"),
        _ => None,
    } {
        return Ok(special.to_owned());
    }
    if bytes.len() != 8 + count * 2 {
        return Err("Invalid numeric digits".into());
    }
    let digits: Vec<_> = bytes[8..]
        .chunks_exact(2)
        .map(|b| u16::from_be_bytes([b[0], b[1]]))
        .collect();
    if digits.iter().any(|d| *d >= 10000) || !matches!(sign, 0 | 0x4000) {
        return Err("Invalid numeric value".into());
    }
    let digit = |index: i32| {
        if index < 0 {
            0
        } else {
            digits.get(index as usize).copied().unwrap_or(0)
        }
    };
    let mut result = if sign == 0x4000 {
        "-".to_owned()
    } else {
        String::new()
    };
    if weight < 0 {
        result.push('0');
    } else {
        for index in 0..=weight {
            result.push_str(&if index == 0 {
                digit(index).to_string()
            } else {
                format!("{:04}", digit(index))
            });
        }
    }
    if scale > 0 {
        let mut fraction = String::new();
        for index in 0..scale.div_ceil(4) {
            fraction.push_str(&format!("{:04}", digit(weight + 1 + index as i32)));
        }
        fraction.truncate(scale);
        result.push('.');
        result.push_str(&fraction);
    }
    Ok(result)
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
    if let tokio_postgres::types::Kind::Domain(inner) = ty.kind() {
        return pg_decode(inner, raw);
    }
    if let tokio_postgres::types::Kind::Array(inner) = ty.kind() {
        return pg_array(inner, raw);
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
            let hex: String = raw.iter().map(|b| format!("{b:02x}")).collect();
            JsonValue::String(format!(
                "{}-{}-{}-{}-{}",
                &hex[..8],
                &hex[8..12],
                &hex[12..16],
                &hex[16..20],
                &hex[20..]
            ))
        }
        _ if matches!(ty.kind(), tokio_postgres::types::Kind::Enum(_)) => {
            JsonValue::String(std::str::from_utf8(raw)?.to_owned())
        }
        _ => {
            return Err(format!(
                "Unsupported PostgreSQL result type {} (OID {})",
                ty.name(),
                ty.oid()
            )
            .into())
        }
    })
}

fn pg_array(inner: &Type, mut bytes: &[u8]) -> Result<JsonValue, PgDecodeError> {
    fn integer(bytes: &mut &[u8]) -> Result<i32, PgDecodeError> {
        if bytes.len() < 4 {
            return Err("Invalid array data".into());
        }
        let value = i32::from_be_bytes(bytes[..4].try_into()?);
        *bytes = &bytes[4..];
        Ok(value)
    }

    fn level(inner: &Type, dims: &[usize], bytes: &mut &[u8]) -> Result<JsonValue, PgDecodeError> {
        let mut values = Vec::with_capacity(dims[0]);
        for _ in 0..dims[0] {
            values.push(if dims.len() > 1 {
                level(inner, &dims[1..], bytes)?
            } else {
                let size = integer(bytes)?;
                if size == -1 {
                    JsonValue::Null
                } else {
                    if size < 0 || size as usize > bytes.len() {
                        return Err("Invalid array element".into());
                    }
                    let value = pg_decode(inner, &bytes[..size as usize])?;
                    *bytes = &bytes[size as usize..];
                    value
                }
            });
        }
        Ok(JsonValue::Array(values))
    }

    let count = integer(&mut bytes)?;
    if !(0..=6).contains(&count) {
        return Err("Invalid array dimensions".into());
    }
    let _nulls = integer(&mut bytes)?;
    let _oid = integer(&mut bytes)?;
    let mut dims = Vec::new();
    for _ in 0..count {
        let size = integer(&mut bytes)?;
        if size < 0 {
            return Err("Invalid array length".into());
        }
        dims.push(size as usize);
        let _lower_bound = integer(&mut bytes)?;
    }
    let value = if dims.is_empty() {
        JsonValue::Array(Vec::new())
    } else {
        level(inner, &dims, &mut bytes)?
    };
    if !bytes.is_empty() {
        return Err("Trailing array data".into());
    }
    Ok(value)
}

// Detect command boundaries without rewriting SQL, parameters or dollar bodies.
fn pg_multiple_statements(sql: &str) -> bool {
    let b = sql.as_bytes();
    let mut i = 0;
    let mut ended = false;
    let mut has_statement = false;
    while i < b.len() {
        if b[i].is_ascii_whitespace() {
            i += 1;
            continue;
        }
        if b[i..].starts_with(b"--") {
            while i < b.len() && b[i] != b'\n' {
                i += 1;
            }
            continue;
        }
        if b[i..].starts_with(b"/*") {
            i += 2;
            let mut depth = 1;
            while i < b.len() && depth > 0 {
                if b[i..].starts_with(b"/*") {
                    depth += 1;
                    i += 2;
                } else if b[i..].starts_with(b"*/") {
                    depth -= 1;
                    i += 2;
                } else {
                    i += 1;
                }
            }
            continue;
        }
        if b[i] == b';' {
            ended = has_statement;
            i += 1;
            continue;
        }
        if ended {
            return true;
        }
        has_statement = true;
        if b[i] == b'\'' || b[i] == b'"' {
            let quote = b[i];
            let escaped = quote == b'\'' && i > 0 && matches!(b[i - 1], b'e' | b'E');
            i += 1;
            while i < b.len() {
                if escaped && b[i] == b'\\' {
                    i = (i + 2).min(b.len());
                } else if b[i] == quote {
                    i += 1;
                    if b.get(i) == Some(&quote) {
                        i += 1;
                    } else {
                        break;
                    }
                } else {
                    i += 1;
                }
            }
        } else if b[i] == b'$' {
            let start = i;
            i += 1;
            while i < b.len() && (b[i].is_ascii_alphanumeric() || b[i] == b'_') {
                i += 1;
            }
            if b.get(i) == Some(&b'$') {
                let marker = &sql[start..=i];
                i += 1;
                if let Some(end) = sql[i..].find(marker) {
                    i += end + marker.len();
                } else {
                    i = b.len();
                }
            }
        } else {
            i += 1;
        }
    }
    false
}

async fn pg_query(client: &PgClient, sql: &str, params: &[PgParam], count: bool) -> PgResult {
    if params.is_empty() && pg_multiple_statements(sql) {
        client.batch_execute(sql).await.map_err(pg_database_error)?;
        // node-pg returns an array of Results; the original FFI reads .rows/.rowCount
        // from that array, so both are undefined. These batches are used for DDL.
        return Ok(None);
    }
    let stream = client
        .query_raw(sql, params.iter())
        .await
        .map_err(pg_database_error)?;
    let mut stream = std::pin::pin!(stream);
    let mut rows = Vec::new();
    while let Some(row) = stream.try_next().await.map_err(pg_database_error)? {
        if !count {
            let mut map = JsonMap::with_capacity(row.columns().len());
            for (index, column) in row.columns().iter().enumerate() {
                let cell = row
                    .try_get::<_, PgCell>(index)
                    .map_err(pg_database_error)?;
                map.insert(column.name().to_owned(), cell.0);
            }
            rows.push(JsonValue::Object(map));
        }
    }
    if count {
        Ok(Some(
            stream
                .rows_affected()
                .map(|n| JsonValue::Number(n.into()))
                .unwrap_or(JsonValue::Null),
        ))
    } else {
        Ok(Some(JsonValue::Array(rows)))
    }
}

pub fn _createConnectionPoolHandle(
    host: &str,
    port: i64,
    database: &str,
    user: &str,
    password: &str,
    idle: i64,
) -> Handle {
    let mut config = tokio_postgres::Config::new();
    config.host(host);
    config.port(u16::try_from(port).expect("PostgreSQL port must fit u16"));
    config.dbname(database);
    config.user(user);
    config.password(password);
    Handle::Pool(Arc::new(PgPool {
        config,
        idle_timeout: Duration::from_millis(idle.max(0) as u64),
        slots: Arc::new(Semaphore::new(PG_POOL_LIMIT)),
        state: Mutex::new(PgPoolState {
            closing: false,
            idle: Vec::new(),
        }),
        open: AtomicUsize::new(0),
        changed: Notify::new(),
    }))
}

fn pg_query_future(
    handle: &Handle,
    sql: &str,
    params: &[Option<JsonValue>],
    count: bool,
) -> BoxFuture<PgResult> {
    let params: Vec<PgParam> = params.iter().map(|value| PgParam(pg_param(value))).collect();
    let sql = sql.to_owned();
    match handle {
        Handle::Pool(pool) => {
            let pool = pool.clone();
            Box::pin(async move {
                let lease = pool.checkout().await?;
                pg_query(lease.client.as_ref().unwrap(), &sql, &params, count).await
            })
        }
        Handle::Dedicated(client) => {
            // Enqueue synchronously, before spawning the waiting future.
            let result = client.query(sql, params, count);
            Box::pin(pg_reply(result))
        }
    }
}

pub fn _query(
    _encode_json: impl Fn(JsonValue) -> String,
    handle: &Handle,
    sql: &str,
    params: &[Option<JsonValue>],
) -> BoxFuture<PgResult> {
    pg_query_future(handle, sql, params, false)
}

pub fn _queryCount(
    _encode_json: impl Fn(JsonValue) -> String,
    handle: &Handle,
    sql: &str,
    params: &[Option<JsonValue>],
) -> BoxFuture<PgResult> {
    pg_query_future(handle, sql, params, true)
}

pub fn _escapeIdentifier(identifier: &[u16]) -> Vec<u16> {
    let mut out = Vec::with_capacity(identifier.len() + 2);
    out.push(b'"' as u16);
    for &unit in identifier {
        out.push(unit);
        if unit == b'"' as u16 {
            out.push(unit);
        }
    }
    out.push(b'"' as u16);
    out
}

pub async fn _dedicate(handle: &Handle) -> Result<Handle, String> {
    match handle {
        Handle::Pool(pool) => pg_dedicate(pool.clone()).await,
        _ => Err("Expected a connection pool".to_owned()),
    }
}

pub fn _release(handle: &Handle) -> BoxFuture<Result<(), String>> {
    match handle {
        Handle::Dedicated(client) => Box::pin(pg_reply(client.release())),
        _ => Box::pin(async { Err("Expected a dedicated connection".to_owned()) }),
    }
}

pub fn _closeHandle(handle: &Handle) -> impl Future<Output = Result<(), String>> + Send + 'static {
    let started = match handle {
        Handle::Pool(pool) => pool.begin_close().map(|()| pool.clone()),
        _ => Err("Expected a connection pool".to_owned()),
    };
    async move {
        let pool = started?;
        pool.finish_close().await
    }
}
