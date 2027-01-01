// @date 2026-11-15
// @file advice.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package service

import (
	"context"
	"errors"
	"fmt"
	"time"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/setup/config"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
)

type AdviceService struct {
	cfg     config.StorageConfig
	adviceR model.AdviceRepository
	videoR  model.VideoRepository
	queue   model.AdviceQueue
}

func NewAdviceService(cfg config.StorageConfig, adviceR model.AdviceRepository, videoR model.VideoRepository, queue model.AdviceQueue) AdviceService {
	return AdviceService{cfg: cfg, adviceR: adviceR, videoR: videoR, queue: queue}
}

func (s *AdviceService) TriggerAdvice(ctx context.Context, userID uuid.UUID, videoID uuid.UUID) (model.Advice, error) {
	video, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: &videoID, UserID: &userID})
	if err != nil {
		return model.Advice{}, err
	}

	if video.Status != model.VideoStatusCompleted {
		return model.Advice{}, model.ErrVideoUploading
	}

	advice, err := s.adviceR.CreateAdvice(ctx, videoID)
	if err != nil {
		return model.Advice{}, err
	}

	if err := s.queue.PublishPoseAdviceRequested(ctx, shared.Job{
		JobID: advice.ID.String(),
	}); err != nil {
		_, _ = s.adviceR.UpdateAdvice(ctx, model.AdvicePartial{ID: advice.ID, Status: new(model.JobStatusFailed), Error: new(new("failed to publish job: " + err.Error()))})
		return model.Advice{}, err
	}

	return advice, nil
}

// GetAdviceByVideoID returns the advice of one of the user's videos, or model.ErrAdviceNotFound.
func (s *AdviceService) GetAdviceByVideoID(ctx context.Context, userID uuid.UUID, videoID uuid.UUID) (model.Advice, error) {
	return s.ownedAdvice(ctx, userID, model.AdviceFilter{ID: &videoID})
}

// ownedAdvice returns the advice matching the filter when its video belongs to the user.
// Advice has no visibility, so only the owner reads it. The advice of somebody else gives the
// same model.ErrAdviceNotFound as a missing one, so its existence does not leak.
func (s *AdviceService) ownedAdvice(ctx context.Context, userID uuid.UUID, filter model.AdviceFilter) (model.Advice, error) {
	if _, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: filter.ID, UserID: &userID}); err != nil {
		return model.Advice{}, adviceNotFound(err)
	}

	advice, err := s.adviceR.GetAdviceByFilter(ctx, filter)
	if err != nil {
		return model.Advice{}, adviceNotFound(err)
	}

	return advice, nil
}

// adviceNotFound turns the repository's generic model.ErrNotFound into model.ErrAdviceNotFound.
func adviceNotFound(err error) error {
	if errors.Is(err, model.ErrNotFound) {
		return model.ErrAdviceNotFound
	}

	return err
}

// RetryAdvice queues the failed advice of one of the user's videos again. Without a failed
// advice it returns model.ErrAdviceNotFound.
func (s *AdviceService) RetryAdvice(ctx context.Context, userID uuid.UUID, videoID uuid.UUID) (model.Advice, error) {
	advice, err := s.ownedAdvice(ctx, userID, model.AdviceFilter{ID: &videoID, Status: new(model.JobStatusFailed)})
	if err != nil {
		return model.Advice{}, err
	}

	advice, err = s.adviceR.UpdateAdvice(ctx, model.AdvicePartial{
		ID:       advice.ID,
		Status:   new(model.JobStatusPending),
		Progress: new(int16(0)),
		Error:    new(*string),
		Result:   new(*shared.Hints),
	})
	if err != nil {
		return model.Advice{}, err
	}

	if err := s.queue.PublishPoseAdviceRequested(ctx, shared.Job{
		JobID: advice.ID.String(),
	}); err != nil {
		_, _ = s.adviceR.UpdateAdvice(ctx, model.AdvicePartial{ID: advice.ID, Status: new(model.JobStatusFailed), Error: new(new("failed to publish job: " + err.Error()))})
		return model.Advice{}, err
	}

	return advice, nil
}

func (s *AdviceService) AdviceStaleDetection(ctx context.Context) error {
	advices, err := s.adviceR.ListAdviceByFilter(ctx, model.AdviceFilter{Status: new(model.JobStatusPending)}, model.Pagination{})
	if err != nil {
		return err
	}

	errStack := []error{}
	s.adviceR.WithTransaction(ctx, func(ctx context.Context) error {
		for _, advice := range advices {
			if advice.CreatedAt.Before(time.Now().Add(-time.Minute * 15)) {
				if _, err := s.adviceR.UpdateAdvice(ctx, model.AdvicePartial{
					ID:     advice.ID,
					Status: new(model.JobStatusFailed),
					Error:  new(new("Job processing timed out")),
				}); err != nil {
					errStack = append(errStack, fmt.Errorf("%v: %w", advice.ID, err))
				}
			}
		}

		return nil
	})

	if len(errStack) > 0 {
		return errors.Join(errStack...)
	}

	return nil
}
