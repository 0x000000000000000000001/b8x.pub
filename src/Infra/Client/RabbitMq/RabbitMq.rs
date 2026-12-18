use futures_util::StreamExt;
use lapin::{options::*, types::FieldTable, BasicProperties, ConnectionProperties};
use std::future::Future;
use std::pin::Pin;
use std::sync::Arc;

type BoxError = Box<dyn std::error::Error + Send + Sync>;
type BoxFuture<T> = Pin<Box<dyn Future<Output = T> + Send>>;

pub struct Connection {
    pub inner: lapin::Connection,
}

pub struct Channel {
    pub inner: lapin::Channel,
    // A channel owns its connection, as in amqplib.
    _connection: Arc<Connection>,
}

pub async fn _createConnectionImpl(
    host: &str,
    port: i64,
    user: &str,
    password: &str,
) -> Result<Connection, BoxError> {
    let port = u16::try_from(port).map_err(|_| "Invalid RabbitMQ port")?;
    let mut uri = lapin::uri::AMQPUri::default();
    uri.authority.host = host.to_owned();
    uri.authority.port = port;
    uri.authority.userinfo.username = user.to_owned();
    uri.authority.userinfo.password = password.to_owned();
    uri.vhost = "/".to_owned();
    uri.query.heartbeat = Some(60);
    uri.query.frame_max = Some(0);
    let inner = lapin::Connection::connect_uri(uri, ConnectionProperties::default()).await?;
    Ok(Connection { inner })
}

pub async fn _createChannelImpl(connection: Arc<Connection>) -> Result<Channel, lapin::Error> {
    let inner = connection.inner.create_channel().await?;
    Ok(Channel {
        inner,
        _connection: connection,
    })
}

pub async fn _assertQueueImpl(channel: &Channel, queue: &str) -> Result<(), lapin::Error> {
    channel
        .inner
        .queue_declare(
            queue.into(),
            QueueDeclareOptions {
                durable: true,
                ..Default::default()
            },
            FieldTable::default(),
        )
        .await?;
    Ok(())
}

pub async fn _sendToQueueImpl(
    channel: &Channel,
    queue: &str,
    message: &str,
) -> Result<(), lapin::Error> {
    channel
        .inner
        .basic_publish(
            "".into(),
            queue.into(),
            BasicPublishOptions::default(),
            message.as_bytes(),
            BasicProperties::default().with_delivery_mode(2),
        )
        .await?
        .await?;
    Ok(())
}

// Every receive and acknowledgement remains registered with Aff. Delivery
// callbacks run serially on the Aff microtask context, never on a Tokio worker.
// An exception in the Effect deliberately prevents acknowledgement.
pub async fn _consumeImpl(
    channel: &Channel,
    queue: &str,
    callback: impl Fn(String) -> BoxFuture<Result<(), String>> + Send + Sync + 'static,
) -> Result<BoxFuture<Result<(), BoxError>>, lapin::Error> {
    let mut consumer = channel
        .inner
        .basic_consume(
            queue.into(),
            "".into(),
            BasicConsumeOptions::default(),
            FieldTable::default(),
        )
        .await?;
    let callback = Arc::new(callback);
    Ok(Box::pin(async move {
        while let Some(delivery) = consumer.next().await.transpose()? {
            let content = String::from_utf8_lossy(&delivery.data).into_owned();
            callback(content).await?;
            delivery.ack(BasicAckOptions::default()).await?;
        }
        Ok(())
    }))
}

pub async fn _closeChannelImpl(channel: &Channel) -> Result<(), lapin::Error> {
    channel.inner.close(200, "OK".into()).await
}

pub async fn _closeConnectionImpl(connection: &Connection) -> Result<(), lapin::Error> {
    connection.inner.close(200, "OK".into()).await
}
