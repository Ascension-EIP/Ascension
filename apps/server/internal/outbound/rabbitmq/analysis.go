// @date 2026-11-13
// @file analysis.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package rabbitmq

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"time"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
	"github.com/rabbitmq/amqp091-go"
)

func (q *RabbitMQ) PublishPoseDetectRequested(ctx context.Context, req shared.PoseDetectRequest) error {
	body, err := json.Marshal(req)
	if err != nil {
		return err
	}

	return q.ch.PublishWithContext(ctx,
		q.cfg.ExchangeEvent,
		routingKeyPoseDetectRequested,
		false, false,
		amqp091.Publishing{
			Timestamp:    time.Now(),
			Body:         body,
			ContentType:  "application/json",
			DeliveryMode: amqp091.Persistent,
		},
	)
}

// ConsumePoseDetectStatus listens to the pose detection status events published by the AI
// worker (routing key pose.detect.status) and forwards each decoded shared.JobStatus to
// handle. Messages are acknowledged once handle returns; malformed or rejected messages
// are dropped (the worker writes the same statuses in the database directly, so losing a
// status event never blocks a job). The consumer runs in a goroutine and stops when ctx
// is cancelled.
func (q *RabbitMQ) ConsumePoseDetectStatus(ctx context.Context, handle func(context.Context, shared.JobStatus) error) error {
	msgs, err := q.ch.Consume(queueAnalysisStatus, "", false, false, false, false, nil)
	if err != nil {
		return fmt.Errorf("consume queue %s: %w", queueAnalysisStatus, err)
	}

	go func() {
		for {
			select {
			case <-ctx.Done():
				return
			case msg, ok := <-msgs:
				if !ok {
					return
				}
				var status shared.JobStatus
				if err := json.Unmarshal(msg.Body, &status); err != nil {
					slog.Error("dropping a malformed pose detect status event", slog.String("err", err.Error()))
					_ = msg.Nack(false, false)
					continue
				}
				if err := handle(ctx, status); err != nil {
					slog.Error("failed to apply a pose detect status event",
						slog.String("job_id", status.JobID),
						slog.String("err", err.Error()))
					_ = msg.Nack(false, false)
					continue
				}
				_ = msg.Ack(false)
			}
		}
	}()

	return nil
}
