// @date 2026-11-13
// @file pose_analysis.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package dto

import (
	"time"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
)

type PoseAnalysis struct {
	ID               uuid.UUID              `db:"id"`
	VideoID          uuid.UUID              `db:"video_id"`
	Type             model.AnalysisType     `db:"type"`
	Status           model.JobStatus        `db:"status"`
	Visibility       model.Visibility       `db:"visibility"`
	Result           *shared.AnalysisResult `db:"result"`
	Error            *string                `db:"error"`
	Progress         int16                  `db:"progress"`
	ProcessingTimeMS *time.Duration         `db:"processing_time_ms"`
	StartedAt        *time.Time             `db:"started_at"`
	CompletedAt      *time.Time             `db:"completed_at"`
	CreatedAt        time.Time              `db:"created_at"`
	UpdatedAt        time.Time              `db:"updated_at"`
}

func (a PoseAnalysis) ToPoseAnalysis() model.PoseAnalysis {
	return model.PoseAnalysis{
		ID:               a.ID,
		VideoID:          a.VideoID,
		Type:             a.Type,
		Status:           a.Status,
		Visibility:       a.Visibility,
		Progress:         a.Progress,
		Result:           a.Result,
		Error:            a.Error,
		ProcessingTimeMS: a.ProcessingTimeMS,
		StartedAt:        a.StartedAt,
		CompletedAt:      a.CompletedAt,
		CreatedAt:        a.CreatedAt,
		UpdatedAt:        a.UpdatedAt,
	}
}

func PoseAnalysesToPoseAnalyses(dto []PoseAnalysis) []model.PoseAnalysis {
	list := []model.PoseAnalysis{}
	for _, item := range dto {
		list = append(list, item.ToPoseAnalysis())
	}

	return list
}

// PoseAnalysisSummary is the subset of analyses columns used in lists, with the climbing
// session of the video.
type PoseAnalysisSummary struct {
	ID                uuid.UUID          `db:"id"`
	VideoID           uuid.UUID          `db:"video_id"`
	ClimbingSessionID *uuid.UUID         `db:"climbing_session_id"`
	Type              model.AnalysisType `db:"type"`
	Status            model.JobStatus    `db:"status"`
	Visibility        model.Visibility   `db:"visibility"`
	Progress          int16              `db:"progress"`
	StartedAt         *time.Time         `db:"started_at"`
	CompletedAt       *time.Time         `db:"completed_at"`
	CreatedAt         time.Time          `db:"created_at"`
}

// ToPoseAnalysisSummary converts the row to the domain model.
func (a PoseAnalysisSummary) ToPoseAnalysisSummary() model.PoseAnalysisSummary {
	return model.PoseAnalysisSummary{
		ID:                a.ID,
		VideoID:           a.VideoID,
		ClimbingSessionID: a.ClimbingSessionID,
		Type:              a.Type,
		Status:            a.Status,
		Visibility:        a.Visibility,
		Progress:          a.Progress,
		StartedAt:         a.StartedAt,
		CompletedAt:       a.CompletedAt,
		CreatedAt:         a.CreatedAt,
	}
}

// PoseAnalysisSummariesToPoseAnalysisSummaries converts rows to domain models.
func PoseAnalysisSummariesToPoseAnalysisSummaries(rows []PoseAnalysisSummary) []model.PoseAnalysisSummary {
	summaries := make([]model.PoseAnalysisSummary, 0, len(rows))
	for _, row := range rows {
		summaries = append(summaries, row.ToPoseAnalysisSummary())
	}

	return summaries
}

// type AnalysisScores struct {
// 	AnalysisID     uuid.UUID   `db:"analysis_id"`
// 	OverallScore   float64     `db:"overall_score"`
// 	TechniqueScore float64     `db:"technique_score"`
// 	PowerScore     float64     `db:"power_score"`
// 	EnduranceScore float64     `db:"endurance_score"`
// 	Details        *[]byte     `db:"details"`
// 	CreatedAt      time.Time   `db:"created_at"`
// }
//
// func (a AnalysisScores) ToAnalysisScores() model.AnalysisScores {
// 	return model.AnalysisScores{
// 		AnalysisID:     a.AnalysisID,
// 		OverallScore:   a.OverallScore,
// 		TechniqueScore: a.TechniqueScore,
// 		PowerScore:     a.PowerScore,
// 		EnduranceScore: a.EnduranceScore,
// 		Details:        a.Details,
// 		CreatedAt:      a.CreatedAt,
// 	}
// }
