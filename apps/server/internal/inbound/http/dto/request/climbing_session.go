// @date 2026-11-12
// @file climbing_session.go
// @brief HTTP request DTOs of the climbing session endpoints.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package request

import (
	"time"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"uuid"
)

// StartClimbingSession is the body of POST /v1/sessions. Every field is optional.
type StartClimbingSession struct {
	GymID          *uuid.UUID  `json:"gym_id"`
	Title          *string     `json:"title"`
	Description    *string     `json:"description"`
	Notes          *string     `json:"notes"`
	StartedAt      *time.Time  `json:"started_at"`
	Visibility     *string     `json:"visibility"`
	ParticipantIDs []uuid.UUID `json:"participant_ids"`
}

// IntoClimbingSessionConfig converts the body; the visibility defaults to private.
func (req StartClimbingSession) IntoClimbingSessionConfig() model.ClimbingSessionConfig {
	visibility := model.VisibilityPrivate
	if req.Visibility != nil {
		visibility = model.Visibility(*req.Visibility)
	}

	return model.ClimbingSessionConfig{
		GymID:          req.GymID,
		Title:          req.Title,
		Description:    req.Description,
		Notes:          req.Notes,
		StartedAt:      req.StartedAt,
		Visibility:     visibility,
		ParticipantIDs: req.ParticipantIDs,
	}
}

// PageQuery is the pagination query string of the list endpoints (?limit=&offset=).
type PageQuery struct {
	Limit  *int `form:"limit"`
	Offset *int `form:"offset"`
}

// IntoPagination converts the query string, applying the default page size.
func (req PageQuery) IntoPagination() (model.Pagination, error) {
	return model.NewPagination(req.Limit, req.Offset)
}

// AddPoseAnalysisToClimbingSession is the body of POST /v1/sessions/:id/analyses.
type AddPoseAnalysisToClimbingSession struct {
	PoseAnalysisID *uuid.UUID `json:"analysis_id" binding:"required"`
}

// UpdateClimbingSession is the body of PUT /v1/sessions/:id. An absent field is left
// unchanged and null clears it: "ended_at": null reopens an ended session.
type UpdateClimbingSession struct {
	Title          Optional[string]      `json:"title" swaggertype:"string"`
	Description    Optional[string]      `json:"description" swaggertype:"string"`
	Notes          Optional[string]      `json:"notes" swaggertype:"string"`
	EndedAt        Optional[time.Time]   `json:"ended_at" swaggertype:"string"`
	Visibility     Optional[string]      `json:"visibility" swaggertype:"string"`
	ParticipantIDs Optional[[]uuid.UUID] `json:"participant_ids" swaggertype:"array,string"`
}

// IntoPartial converts the body into a partial update of the user's session.
func (req UpdateClimbingSession) IntoPartial(id uuid.UUID, userID uuid.UUID) model.ClimbingSessionPartial {
	var visibility *model.Visibility
	if req.Visibility.Set {
		var v model.Visibility
		if req.Visibility.Value != nil {
			v = model.Visibility(*req.Visibility.Value)
		}
		visibility = &v
	}

	return model.ClimbingSessionPartial{
		ID:          id,
		UserID:      userID,
		Title:       req.Title.Patch(),
		Description: req.Description.Patch(),
		Notes:       req.Notes.Patch(),
		EndedAt:     req.EndedAt.Patch(),
		Visibility:  visibility,
	}
}

// IntoParticipantIDs converts the participant_ids field: nil when the field is absent
// (leave the participants unchanged), otherwise the list to set (null or [] clears it).
func (req UpdateClimbingSession) IntoParticipantIDs() []uuid.UUID {
	if !req.ParticipantIDs.Set {
		return nil
	}
	if req.ParticipantIDs.Value == nil {
		return []uuid.UUID{}
	}

	return *req.ParticipantIDs.Value
}
