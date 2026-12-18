package Infra_RateLimit_Postgres_RateLimit

import (
	"context"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
)

type rateLimitQuerier interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}

const rateLimitUpsertSQL = `INSERT INTO rate_limit (key, points, expire) VALUES ($1, 1, $2)
ON CONFLICT (key) DO UPDATE SET
  points = CASE WHEN rate_limit.expire <= $3 THEN 1 ELSE rate_limit.points + 1 END,
  expire = CASE WHEN rate_limit.expire <= $3 THEN $2 ELSE rate_limit.expire END
RETURNING points`

func _Consume(ctx context.Context, querier rateLimitQuerier, key string, maxPoints int64, durationSec int64) (bool, error) {
	if querier == nil {
		return false, fmt.Errorf("rate_limit: invalid Postgres handle")
	}
	nowMs := time.Now().UnixMilli()
	expireMs := nowMs + durationSec*1000
	var used int64
	err := querier.QueryRow(ctx, rateLimitUpsertSQL, key, expireMs, nowMs).Scan(&used)
	if err != nil {
		return false, err
	}
	return used <= maxPoints, nil
}
