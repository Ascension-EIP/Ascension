// @date 2026-11-13
// @file analysis.go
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
	"sync"
	"time"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/setup/config"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
)

type AnalysisService struct {
	cfg       config.StorageConfig
	analysisR model.AnalysisRepository
	videoR    model.VideoRepository
	queue     model.AnalysisQueue

	statusMu   sync.Mutex
	statusSubs map[uuid.UUID]map[chan shared.JobStatus]struct{}
}

func NewAnalysisService(cfg config.StorageConfig, analysisR model.AnalysisRepository, videoR model.VideoRepository, queue model.AnalysisQueue) AnalysisService {
	return AnalysisService{cfg: cfg, analysisR: analysisR, videoR: videoR, queue: queue, statusSubs: map[uuid.UUID]map[chan shared.JobStatus]struct{}{}}
}

// SubscribeAnalysisStatus verifies the user owns the analysis and returns a channel
// receiving the status events published by the AI worker, plus the unsubscribe function
// to call when the consumer is done (SSE client disconnect, terminal status, ...).
func (s *AnalysisService) SubscribeAnalysisStatus(ctx context.Context, analysisID uuid.UUID, userID uuid.UUID) (<-chan shared.JobStatus, func(), error) {
	if _, err := s.GetAnalysisByUser(ctx, analysisID, userID); err != nil {
		return nil, nil, err
	}

	updates := make(chan shared.JobStatus, 8)
	s.statusMu.Lock()
	if s.statusSubs[analysisID] == nil {
		s.statusSubs[analysisID] = map[chan shared.JobStatus]struct{}{}
	}
	s.statusSubs[analysisID][updates] = struct{}{}
	s.statusMu.Unlock()

	unsubscribe := func() {
		s.statusMu.Lock()
		delete(s.statusSubs[analysisID], updates)
		if len(s.statusSubs[analysisID]) == 0 {
			delete(s.statusSubs, analysisID)
		}
		s.statusMu.Unlock()
	}
	return updates, unsubscribe, nil
}

// notifyStatusSubscribers pushes a status event to every subscriber of the analysis.
// Slow subscribers drop the event rather than block the consumer.
func (s *AnalysisService) notifyStatusSubscribers(status shared.JobStatus) {
	id, err := uuid.Parse(status.JobID)
	if err != nil {
		return
	}

	s.statusMu.Lock()
	defer s.statusMu.Unlock()
	for ch := range s.statusSubs[id] {
		select {
		case ch <- status:
		default:
		}
	}
}

func (s *AnalysisService) TriggerAnalysis(ctx context.Context, userID uuid.UUID, analysisConfig model.AnalysisConfig) (model.Analysis, error) {
	if err := analysisConfig.Validate(); err != nil {
		return model.Analysis{}, fmt.Errorf("validate analysisConfig: %w", err)
	}

	video, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: &analysisConfig.VideoID, UserID: &userID})
	if err != nil {
		return model.Analysis{}, err
	}

	if video.Status != model.VideoStatusCompleted {
		return model.Analysis{}, model.ErrVideoUploading
	}

	analysis, err := s.analysisR.CreateAnalysis(ctx, model.Analysis{VideoID: analysisConfig.VideoID, Type: analysisConfig.Type, Visibility: analysisConfig.Visibility})
	if err != nil {
		return model.Analysis{}, err
	}

	if err := s.queue.PublishPoseDetectRequested(ctx, shared.PoseDetectRequest{
		JobID:     analysis.ID.String(),
		ObjectKey: video.ObjectKey,
	}); err != nil {
		_, _ = s.analysisR.UpdateAnalysis(ctx, model.AnalysisPartial{ID: analysis.ID, Status: new(model.JobStatusFailed), Error: new(new("failed to publish job: " + err.Error()))})
		return model.Analysis{}, err
	}

	return analysis, nil
}

func (s *AnalysisService) GetAnalysisByID(ctx context.Context, videoID uuid.UUID) (model.Analysis, error) {
	analysis, err := s.analysisR.GetAnalysisByFilter(ctx, model.AnalysisFilter{ID: &videoID})
	if err != nil {
		return model.Analysis{}, err
	}

	return analysis, nil
}

func (s *AnalysisService) GetAnalysisByUser(ctx context.Context, analysisID uuid.UUID, userID uuid.UUID) (model.Analysis, error) {
	analysis, err := s.analysisR.GetAnalysisByFilter(ctx, model.AnalysisFilter{ID: &analysisID})
	if err != nil {
		return model.Analysis{}, analysisNotFound(err)
	}
	if _, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: &analysis.VideoID, UserID: &userID}); err != nil {
		return model.Analysis{}, analysisNotFound(err)
	}
	return analysis, nil
}

// ApplyPoseDetectStatus applies a status event published by the AI worker on
// pose.detect.status to the analysis it refers to. Unknown job IDs are tolerated:
// the analysis may have been deleted while the job was still running.
func (s *AnalysisService) ApplyPoseDetectStatus(ctx context.Context, status shared.JobStatus) error {
	id, err := uuid.Parse(status.JobID)
	if err != nil {
		return fmt.Errorf("parse job id %q: %w", status.JobID, err)
	}
	analysis, err := s.analysisR.GetAnalysisByFilter(ctx, model.AnalysisFilter{ID: &id})
	if err != nil {
		return analysisNotFound(err)
	}

	jobStatus, err := JobStatusFromWorker(status.Status)
	if err != nil {
		return err
	}
	partial := model.AnalysisPartial{ID: analysis.ID, Status: new(jobStatus)}
	switch status.Status {
	case shared.Started:
		started := time.Now()
		partial.StartedAt = new(&started)
	case shared.Success:
		completed := time.Now()
		partial.CompletedAt = new(&completed)
	case shared.Failed:
		completed := time.Now()
		partial.CompletedAt = new(&completed)
		if status.Message != nil {
			partial.Error = new(status.Message)
		}
	}

	_, err = s.analysisR.UpdateAnalysis(ctx, partial)
	if err != nil {
		return err
	}
	s.notifyStatusSubscribers(status)
	return nil
}

// JobStatusFromWorker maps the worker's status to the analysis job status.
func JobStatusFromWorker(status shared.Status) (model.JobStatus, error) {
	switch status {
	case shared.Pending:
		return model.JobStatusPending, nil
	case shared.Started:
		return model.JobStatusStarted, nil
	case shared.Running:
		return model.JobStatusRunning, nil
	case shared.Success:
		return model.JobStatusSuccess, nil
	case shared.Failed:
		return model.JobStatusFailed, nil
	default:
		return "", fmt.Errorf("unknown job status %q", status)
	}
}

// ListAnalyses returns one page of the analyses of the user's videos, newest first, with
// the climbing session of each one (nil for an analysis outside any session).
func (s *AnalysisService) ListAnalyses(ctx context.Context, userID uuid.UUID, pagination model.Pagination) (model.AnalysisSummaryPage, error) {
	analyses, total, err := s.analysisR.ListAnalysisSummariesByUserID(ctx, userID, pagination)
	if err != nil {
		return model.AnalysisSummaryPage{}, err
	}

	return model.AnalysisSummaryPage{Analyses: analyses, Total: total, Pagination: pagination}, nil
}

// DeleteAnalysis deletes one of the user's analyses after verifying video ownership.
func (s *AnalysisService) DeleteAnalysis(ctx context.Context, analysisID uuid.UUID, userID uuid.UUID) error {
	analysis, err := s.analysisR.GetAnalysisByFilter(ctx, model.AnalysisFilter{ID: &analysisID})
	if err != nil {
		return analysisNotFound(err)
	}
	if _, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: &analysis.VideoID, UserID: &userID}); err != nil {
		return analysisNotFound(err)
	}
	return analysisNotFound(s.analysisR.DeleteAnalysis(ctx, analysisID))
}

func (s *AnalysisService) AnalysisStaleDetection(ctx context.Context) error {
	analyses, err := s.analysisR.ListAnalysisByFilter(ctx, model.AnalysisFilter{Status: new(model.JobStatusPending)}, model.Pagination{Limit: 0, Offset: 0})
	if err != nil {
		return err
	}

	errStack := []error{}
	s.analysisR.WithTransaction(ctx, func(ctx context.Context) error {
		for _, analysis := range analyses {
			if analysis.CreatedAt.Before(time.Now().Add(-time.Minute * 15)) {
				if _, err := s.analysisR.UpdateAnalysis(ctx, model.AnalysisPartial{ID: analysis.ID, Status: new(model.JobStatusFailed), Error: new(new("Job processing timed out"))}); err != nil {
					errStack = append(errStack, fmt.Errorf("%v: %w", analysis.ID, err))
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
