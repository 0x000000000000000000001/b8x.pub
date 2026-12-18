<?php
declare(strict_types=1);

namespace Infra\Client\RabbitMq;

use Amp\Cancellation;
use Thesis\Amqp\Client;
use Thesis\Amqp\Config;
use Thesis\Amqp\DeliveryMessage;
use Thesis\Amqp\DeliveryMode;
use Thesis\Amqp\Message;

function _createConnectionImpl(
    Cancellation $cancel,
    string $host,
    int $port,
    string $user,
    string $password,
): Client {
    $client = new Client(
        new Config(
            urls: ["{$host}:{$port}"],
            user: $user,
            password: $password,
        ),
    );
    $client->connect($cancel);
    return $client;
}

function _createChannelImpl(Cancellation $cancel, object $connection): object
{
    return $connection->channel($cancel);
}

function _assertQueueImpl(object $channel, string $queue): void
{
    $channel->queueDeclare(queue: $queue, durable: true);
}

function _sendToQueueImpl(object $channel, string $queue, string $content): void
{
    $channel->publish(
        message: new Message(body: $content, deliveryMode: DeliveryMode::Persistent),
        routingKey: $queue,
    );
}

function _consumeImpl(object $channel, string $queue, callable $onMessage): void
{
    $channel->consume(
        callback: static function (DeliveryMessage $delivery) use ($onMessage): void {
            $onMessage($delivery->message->body);
            $delivery->ack();
        },
        queue: $queue,
    );
}

function _closeConnectionImpl(Cancellation $cancel, object $connection): void
{
    $connection->disconnect(cancellation: $cancel);
}

function _closeChannelImpl(Cancellation $cancel, object $channel): void
{
    $channel->close(cancellation: $cancel);
}
