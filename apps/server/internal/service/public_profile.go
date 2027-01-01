// @date 2027-01-01
// @file public_profile.go
// @brief Public page of a user: relation with the viewer and visible analyses.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2027 Ascension
// @status done
package service

import (
	"context"
	"errors"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
)

// PublicProfileService shows a user to the others.
type PublicProfileService struct {
	userR         model.UserRepository
	friendshipR   model.FriendshipRepository
	poseAnalysisR model.PoseAnalysisRepository
}

// NewPublicProfileService builds a PublicProfileService.
func NewPublicProfileService(userR model.UserRepository, friendshipR model.FriendshipRepository, poseAnalysisR model.PoseAnalysisRepository) PublicProfileService {
	return PublicProfileService{userR: userR, friendshipR: friendshipR, poseAnalysisR: poseAnalysisR}
}

// GetPublicProfile returns the page of userID as viewerID may see it. An unknown user, a
// deactivated one and a blocked pair all give model.ErrUserNotFound, so a blocked user
// cannot tell they were blocked.
func (s *PublicProfileService) GetPublicProfile(ctx context.Context, viewerID uuid.UUID, userID uuid.UUID, pagination model.Pagination) (model.PublicProfile, error) {
	active := model.UserStatusActive
	user, err := s.userR.GetUserByFilter(ctx, model.UserFilter{ID: &userID, Status: &active})
	if errors.Is(err, model.ErrNotFound) {
		return model.PublicProfile{}, model.ErrUserNotFound
	}
	if err != nil {
		return model.PublicProfile{}, err
	}

	relation, friendshipID, err := relationBetween(ctx, s.friendshipR, viewerID, userID)
	if err != nil {
		return model.PublicProfile{}, err
	}

	// A user without a profile row still has a page.
	profile, err := s.userR.GetUserProfileByFilter(ctx, model.UserProfileFilter{UserID: &userID})
	if err != nil && !errors.Is(err, model.ErrNotFound) {
		return model.PublicProfile{}, err
	}

	analyses, total, err := s.poseAnalysisR.ListVisiblePoseAnalysisSummaries(ctx, userID, visibleTo(relation), pagination)
	if err != nil {
		return model.PublicProfile{}, err
	}

	return model.PublicProfile{
		User:            model.UserCard{ID: user.ID, Username: string(user.Username)},
		Bio:             profile.Bio,
		ClimbingLevel:   profile.ClimbingLevel,
		GradingSystem:   profile.GradingSystem,
		AvatarObjectKey: profile.AvatarObjectKey,
		Relation:        relation,
		FriendshipID:    friendshipID,
		Analyses:        model.PoseAnalysisSummaryPage{Analyses: analyses, Total: total, Pagination: pagination},
	}, nil
}

// relationBetween returns what userID is to viewerID and the friendship of the pair, if any.
// A blocked pair gives model.ErrUserNotFound.
func relationBetween(ctx context.Context, friendshipR model.FriendshipRepository, viewerID uuid.UUID, userID uuid.UUID) (model.UserRelation, *uuid.UUID, error) {
	if viewerID == userID {
		return model.UserRelationSelf, nil, nil
	}

	friendship, err := friendshipR.GetFriendshipBetween(ctx, viewerID, userID)
	if errors.Is(err, model.ErrNotFound) {
		return model.UserRelationNone, nil, nil
	}
	if err != nil {
		return "", nil, err
	}
	if friendship.Status == model.FriendshipBlocked {
		return "", nil, model.ErrUserNotFound
	}

	return friendship.RelationTo(viewerID), &friendship.ID, nil
}

// visibleTo returns the visibilities of the analyses a viewer with the relation may see.
func visibleTo(relation model.UserRelation) []model.Visibility {
	switch relation {
	case model.UserRelationSelf:
		return []model.Visibility{model.VisibilityPublic, model.VisibilityFriends, model.VisibilityPrivate}
	case model.UserRelationFriends:
		return []model.Visibility{model.VisibilityPublic, model.VisibilityFriends}
	default:
		return []model.Visibility{model.VisibilityPublic}
	}
}
