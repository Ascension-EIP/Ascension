// @date 2026-09-20
// @file pose_analysis.go
// @brief File description.
// @project Ascension
// @author DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package request

import (
	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
)

type CreatePoseAnalysisRequest struct {
	VideoID    uuid.UUID `json:"video_id" binding:"required"`
	Type       string    `json:"type" binding:"required"`
	Visibility string    `json:"visibility" binding:"required"`
}

func (req CreatePoseAnalysisRequest) IntoPoseAnalysisConfig() model.PoseAnalysisConfig {
	return model.PoseAnalysisConfig{
		VideoID:    req.VideoID,
		Type:       model.AnalysisType(req.Type),
		Visibility: model.Visibility(req.Visibility),
	}
}
