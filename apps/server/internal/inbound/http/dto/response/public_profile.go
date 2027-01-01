// @date 2027-01-01
// @file public_profile.go
// @brief HTTP response DTO of the public page of a user.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2027 Ascension
// @status done
package response

import (
	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
)

// PublicProfile is the page of a user (GET /v1/users/:id/profile). It never holds the
// email, the names, the body measurements or the body constraints.
type PublicProfile struct {
	ID              uuid.UUID               `json:"id"`
	Username        string                  `json:"username"`
	Bio             *string                 `json:"bio"`
	ClimbingLevel   *string                 `json:"climbing_level"`
	GradingSystem   *model.GradingSystem    `json:"grading_system"`
	AvatarObjectKey *string                 `json:"avatar_object_key"`
	Relation        model.UserRelation      `json:"relation"`
	FriendshipID    *uuid.UUID              `json:"friendship_id"`
	Analyses        PoseAnalysisSummaryList `json:"analyses"`
}

// PublicProfileToResponse converts the page of a user.
func PublicProfileToResponse(profile model.PublicProfile) PublicProfile {
	return PublicProfile{
		ID:              profile.User.ID,
		Username:        profile.User.Username,
		Bio:             profile.Bio,
		ClimbingLevel:   profile.ClimbingLevel,
		GradingSystem:   profile.GradingSystem,
		AvatarObjectKey: profile.AvatarObjectKey,
		Relation:        profile.Relation,
		FriendshipID:    profile.FriendshipID,
		Analyses:        PoseAnalysisSummaryPageToResponse(profile.Analyses),
	}
}
