// @date 2026-11-13
// @file pose_analysis.go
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
	"slices"
	"time"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/setup/config"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
)

type PoseAnalysisService struct {
	cfg           config.StorageConfig
	poseAnalysisR model.PoseAnalysisRepository
	videoR        model.VideoRepository
	friendshipR   model.FriendshipRepository
	queue         model.PoseAnalysisQueue
}

func NewPoseAnalysisService(cfg config.StorageConfig, poseAnalysisR model.PoseAnalysisRepository, videoR model.VideoRepository, friendshipR model.FriendshipRepository, queue model.PoseAnalysisQueue) PoseAnalysisService {
	return PoseAnalysisService{cfg: cfg, poseAnalysisR: poseAnalysisR, videoR: videoR, friendshipR: friendshipR, queue: queue}
}

func (s *PoseAnalysisService) TriggerPoseAnalysis(ctx context.Context, userID uuid.UUID, poseAnalysisConfig model.PoseAnalysisConfig) (model.PoseAnalysis, error) {
	if err := poseAnalysisConfig.Validate(); err != nil {
		return model.PoseAnalysis{}, fmt.Errorf("validate poseAnalysisConfig: %w", err)
	}

	video, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: &poseAnalysisConfig.VideoID, UserID: &userID})
	if err != nil {
		return model.PoseAnalysis{}, err
	}

	if video.Status != model.VideoStatusCompleted {
		return model.PoseAnalysis{}, model.ErrVideoUploading
	}

	analysis, err := s.poseAnalysisR.CreatePoseAnalysis(ctx, model.PoseAnalysis{VideoID: poseAnalysisConfig.VideoID, Type: poseAnalysisConfig.Type, Visibility: poseAnalysisConfig.Visibility})
	if err != nil {
		return model.PoseAnalysis{}, err
	}

	if err := s.queue.PublishPoseDetectRequested(ctx, shared.PoseDetectRequest{
		JobID:     analysis.ID.String(),
		ObjectKey: video.ObjectKey,
	}); err != nil {
		_, _ = s.poseAnalysisR.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: analysis.ID, Status: new(model.JobStatusFailed), Error: new(new("failed to publish job: " + err.Error()))})
		return model.PoseAnalysis{}, err
	}

	return analysis, nil
}

// GetPoseAnalysisByID returns an analysis viewerID may see: their own, a friend's one shared
// with friends, or a public one. An analysis hidden from the viewer gives the same
// model.ErrAnalysisNotFound as an unknown one, so its existence does not leak.
func (s *PoseAnalysisService) GetPoseAnalysisByID(ctx context.Context, viewerID uuid.UUID, id uuid.UUID) (model.PoseAnalysis, error) {
	analysis, err := s.poseAnalysisR.GetPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{ID: &id})
	if err != nil {
		return model.PoseAnalysis{}, analysisNotFound(err)
	}

	video, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: &analysis.VideoID})
	if err != nil {
		return model.PoseAnalysis{}, analysisNotFound(err)
	}

	relation, _, err := relationBetween(ctx, s.friendshipR, viewerID, video.UserID)
	if errors.Is(err, model.ErrUserNotFound) {
		return model.PoseAnalysis{}, model.ErrAnalysisNotFound
	}
	if err != nil {
		return model.PoseAnalysis{}, err
	}

	if !slices.Contains(visibleTo(relation), analysis.Visibility) {
		return model.PoseAnalysis{}, model.ErrAnalysisNotFound
	}

	return analysis, nil
}

// ListPoseAnalyses returns one page of the analyses of the user's videos, newest first, with
// the climbing session of each one (nil for an analysis outside any session).
func (s *PoseAnalysisService) ListPoseAnalyses(ctx context.Context, userID uuid.UUID, pagination model.Pagination) (model.PoseAnalysisSummaryPage, error) {
	analyses, total, err := s.poseAnalysisR.ListPoseAnalysisSummariesByUserID(ctx, userID, pagination)
	if err != nil {
		return model.PoseAnalysisSummaryPage{}, err
	}

	return model.PoseAnalysisSummaryPage{Analyses: analyses, Total: total, Pagination: pagination}, nil
}

// DeletePoseAnalysis deletes one of the user's pose analyses after verifying video ownership.
func (s *PoseAnalysisService) DeletePoseAnalysis(ctx context.Context, poseAnalysisID uuid.UUID, userID uuid.UUID) error {
	analysis, err := s.poseAnalysisR.GetPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{ID: &poseAnalysisID})
	if err != nil {
		return analysisNotFound(err)
	}
	if _, err := s.videoR.GetVideoByFilter(ctx, model.VideoFilter{ID: &analysis.VideoID, UserID: &userID}); err != nil {
		return analysisNotFound(err)
	}
	return analysisNotFound(s.poseAnalysisR.DeletePoseAnalysis(ctx, poseAnalysisID))
}

func (s *PoseAnalysisService) PoseAnalysisStaleDetection(ctx context.Context) error {
	analyses, err := s.poseAnalysisR.ListPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{Status: new(model.JobStatusPending)}, model.Pagination{Limit: 0, Offset: 0})
	if err != nil {
		return err
	}

	errStack := []error{}
	s.poseAnalysisR.WithTransaction(ctx, func(ctx context.Context) error {
		for _, analysis := range analyses {
			if analysis.CreatedAt.Before(time.Now().Add(-time.Minute * 15)) {
				if _, err := s.poseAnalysisR.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: analysis.ID, Status: new(model.JobStatusFailed), Error: new(new("Job processing timed out"))}); err != nil {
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
