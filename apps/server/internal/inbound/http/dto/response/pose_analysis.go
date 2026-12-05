// @date 2026-11-13
// @file pose_analysis.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package response

import (
	"time"
	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
)

type PoseAnalysisResponse struct {
	ID               uuid.UUID              `json:"id"`
	VideoID          uuid.UUID              `json:"video_id"`
	Type             model.AnalysisType     `json:"type"`
	Status           model.JobStatus        `json:"status"`
	Visibility       model.Visibility       `json:"visibility"`
	Progress         int16                  `json:"progress"`
	Result           *shared.AnalysisResult `json:"result"`
	Error            *string                `json:"error"`
	ProcessingTimeMS *time.Duration         `json:"processing_time_ms"`
	StartedAt        *time.Time             `json:"started_at"`
	CompletedAt      *time.Time             `json:"completed_at"`
	CreatedAt        time.Time              `json:"created_at"`
	UpdatedAt        time.Time              `json:"updated_at"`
}

func PoseAnalysisToResponse(analysis model.PoseAnalysis) PoseAnalysisResponse {
	return PoseAnalysisResponse{
		ID:               analysis.ID,
		VideoID:          analysis.VideoID,
		Type:             analysis.Type,
		Status:           analysis.Status,
		Visibility:       analysis.Visibility,
		Progress:         analysis.Progress,
		Result:           analysis.Result,
		Error:            analysis.Error,
		ProcessingTimeMS: analysis.ProcessingTimeMS,
		StartedAt:        analysis.StartedAt,
		CompletedAt:      analysis.CompletedAt,
		CreatedAt:        analysis.CreatedAt,
		UpdatedAt:        analysis.UpdatedAt,
	}
}
