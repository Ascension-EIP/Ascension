// @date 2027-01-01
// @file public_profile_test.go
// @brief Endpoint tests of DELETE /v1/friends/:userId and GET /v1/users/:id/profile.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2027 Ascension
// @status done
package router

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"slices"
	"testing"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/testutil/memrepo"
)

type publicProfileBody struct {
	ID           uuid.UUID        `json:"id"`
	Username     string           `json:"username"`
	Bio          *string          `json:"bio"`
	Relation     string           `json:"relation"`
	FriendshipID *uuid.UUID       `json:"friendship_id"`
	Analyses     analysisListBody `json:"analyses"`
}

func TestPublicProfile(t *testing.T) {
	repo := memrepo.New()
	testPublicProfile(t, socialFixture{
		repo:       repo,
		createUser: func(_ *testing.T, username string) uuid.UUID { return repo.AddUser(username) },
		deactivate: func(_ *testing.T, id uuid.UUID) { repo.DeactivateUser(id) },
		block:      func(_ *testing.T, requesterID, addresseeID uuid.UUID) { repo.BlockPair(requesterID, addresseeID) },
	})
}

// testPublicProfile follows alice looking at bob's page, before, during and after their
// friendship: memrepo in the unit test, PostgreSQL in the integration test.
func testPublicProfile(t *testing.T, fx socialFixture) {
	t.Helper()

	ctx := context.Background()
	alice, bob := fx.createUser(t, "alice"), fx.createUser(t, "bob")
	blocker, gone := fx.createUser(t, "blocker"), fx.createUser(t, "gone")
	fx.block(t, blocker, alice)
	fx.deactivate(t, gone)

	bio, weight := "Slab lover", float32(70)
	if _, err := fx.repo.CreateUserProfile(ctx, model.UserProfile{UserID: bob, Bio: &bio, WeightKG: &weight}); err != nil {
		t.Fatalf("CreateUserProfile() error = %v", err)
	}

	analyses := map[model.Visibility]uuid.UUID{}
	for _, visibility := range []model.Visibility{model.VisibilityPrivate, model.VisibilityFriends, model.VisibilityPublic} {
		analyses[visibility] = addAnalysis(t, fx.repo, bob, visibility)
	}
	addAnalysis(t, fx.repo, alice, model.VisibilityPublic) // Never on bob's page.
	public, friendsOnly, private := analyses[model.VisibilityPublic], analyses[model.VisibilityFriends], analyses[model.VisibilityPrivate]

	api := newTestAPI(t, fx.repo)
	aliceToken, bobToken := api.token(alice), api.token(bob)
	bobPage := "/v1/users/" + bob.String() + "/profile"

	// wantPage reads bob's page and checks the relation and the analyses, newest first.
	wantPage := func(token string, relation string, want ...uuid.UUID) publicProfileBody {
		t.Helper()
		rec := api.do(http.MethodGet, bobPage, token, nil)
		var page publicProfileBody
		expect(t, rec, http.StatusOK, &page)

		got := []uuid.UUID{}
		for _, analysis := range page.Analyses.Analyses {
			got = append(got, analysis.ID)
		}
		if page.Relation != relation || !slices.Equal(got, want) || page.Analyses.Total != len(want) {
			t.Errorf("page = %+v, want relation %s and analyses %v", page, relation, want)
		}
		if page.ID != bob || page.Username != "bob" || page.Bio == nil || *page.Bio != bio {
			t.Errorf("page = %+v, want bob's", page)
		}

		var fields map[string]any
		if err := json.Unmarshal(rec.Body.Bytes(), &fields); err != nil {
			t.Fatalf("Unmarshal() error = %v", err)
		}
		allowed := []string{"id", "username", "bio", "climbing_level", "grading_system", "avatar_object_key", "relation", "friendship_id", "analyses"}
		for field := range fields {
			if !slices.Contains(allowed, field) {
				t.Errorf("field %q leaks in the page", field)
			}
		}
		return page
	}

	expect(t, api.do(http.MethodGet, bobPage, "", nil), http.StatusUnauthorized, nil)
	expect(t, api.do(http.MethodGet, "/v1/users/not-a-uuid/profile", aliceToken, nil), http.StatusBadRequest, nil)
	expect(t, api.do(http.MethodGet, bobPage+"?limit=0", aliceToken, nil), http.StatusBadRequest, nil)
	expect(t, api.do(http.MethodGet, bobPage+"?limit=many", aliceToken, nil), http.StatusBadRequest, nil)
	// An unknown user, a deactivated one and a blocked pair look the same, both ways.
	expect(t, api.do(http.MethodGet, "/v1/users/"+uuid.NewV7().String()+"/profile", aliceToken, nil), http.StatusNotFound, nil)
	expect(t, api.do(http.MethodGet, "/v1/users/"+gone.String()+"/profile", aliceToken, nil), http.StatusNotFound, nil)
	expect(t, api.do(http.MethodGet, "/v1/users/"+blocker.String()+"/profile", aliceToken, nil), http.StatusNotFound, nil)
	expect(t, api.do(http.MethodGet, "/v1/users/"+alice.String()+"/profile", api.token(blocker), nil), http.StatusNotFound, nil)

	// The admin routes next to it stay closed.
	expect(t, api.do(http.MethodGet, "/v1/users/"+bob.String(), aliceToken, nil), http.StatusUnauthorized, nil)

	if page := wantPage(aliceToken, "none", public); page.FriendshipID != nil {
		t.Errorf("friendship_id = %v, want null", page.FriendshipID)
	}
	wantPage(bobToken, "self", public, friendsOnly, private)

	// A user without a profile row still has a page.
	expect(t, api.do(http.MethodGet, "/v1/users/"+alice.String()+"/profile", bobToken, nil), http.StatusOK, nil)

	// -- Friendship -- //

	removeBob := "/v1/friends/" + bob.String()
	expect(t, api.do(http.MethodDelete, removeBob, "", nil), http.StatusUnauthorized, nil)
	expect(t, api.do(http.MethodDelete, "/v1/friends/not-a-uuid", aliceToken, nil), http.StatusBadRequest, nil)
	expect(t, api.do(http.MethodDelete, "/v1/friends/"+alice.String(), aliceToken, nil), http.StatusBadRequest, nil)
	expect(t, api.do(http.MethodDelete, removeBob, aliceToken, nil), http.StatusNotFound, nil)
	// A block is not a friendship: removing it would unblock.
	expect(t, api.do(http.MethodDelete, "/v1/friends/"+blocker.String(), aliceToken, nil), http.StatusNotFound, nil)
	expect(t, api.do(http.MethodGet, "/v1/users/"+blocker.String()+"/profile", aliceToken, nil), http.StatusNotFound, nil)

	var request friendshipBody
	expect(t, api.do(http.MethodPost, "/v1/friends/requests/"+bob.String(), aliceToken, nil), http.StatusCreated, &request)
	// A pending request gives no access, and is not a friendship to remove.
	if page := wantPage(aliceToken, "request_sent", public); page.FriendshipID == nil || *page.FriendshipID != request.ID {
		t.Errorf("friendship_id = %v, want the request", page.FriendshipID)
	}
	expect(t, api.do(http.MethodDelete, removeBob, aliceToken, nil), http.StatusNotFound, nil)

	api = newTestAPI(t, fx.repo) // /v1/friends allows 10 requests per minute.
	var alicePage publicProfileBody
	expect(t, api.do(http.MethodGet, "/v1/users/"+alice.String()+"/profile", bobToken, nil), http.StatusOK, &alicePage)
	if alicePage.Relation != "request_received" {
		t.Errorf("relation = %s, want request_received", alicePage.Relation)
	}

	expect(t, api.do(http.MethodPut, "/v1/friends/requests/"+request.ID.String(), bobToken, map[string]any{"action": "accept"}), http.StatusOK, nil)
	wantPage(aliceToken, "friends", public, friendsOnly)

	var second publicProfileBody
	expect(t, api.do(http.MethodGet, bobPage+"?limit=1&offset=1", aliceToken, nil), http.StatusOK, &second)
	if len(second.Analyses.Analyses) != 1 || second.Analyses.Analyses[0].ID != friendsOnly || second.Analyses.Total != 2 || second.Analyses.Limit != 1 || second.Analyses.Offset != 1 {
		t.Errorf("second page = %+v, want the friends-only analysis", second.Analyses)
	}

	// The addressee can remove the friendship too; the access ends at once.
	expect(t, api.do(http.MethodDelete, "/v1/friends/"+alice.String(), bobToken, nil), http.StatusNoContent, nil)
	wantPage(aliceToken, "none", public)
	expect(t, api.do(http.MethodDelete, removeBob, aliceToken, nil), http.StatusNotFound, nil)
	expect(t, api.do(http.MethodPost, "/v1/friends/requests/"+bob.String(), aliceToken, nil), http.StatusCreated, nil)
}

func addAnalysis(t *testing.T, repo testRepo, userID uuid.UUID, visibility model.Visibility) uuid.UUID {
	t.Helper()

	ctx := context.Background()
	video := model.Video{ID: uuid.NewV7(), UserID: userID, ObjectKey: uuid.NewV7().String() + ".mp4", Status: model.VideoStatusCompleted, Visibility: model.VisibilityPrivate, ContentType: "video/mp4"}
	if err := repo.CreateVideo(ctx, video); err != nil {
		t.Fatalf("CreateVideo() error = %v", err)
	}
	analysis, err := repo.CreatePoseAnalysis(ctx, model.PoseAnalysis{VideoID: video.ID, Type: model.AnalysisType2D, Visibility: visibility})
	if err != nil {
		t.Fatalf("CreatePoseAnalysis() error = %v", err)
	}

	return analysis.ID
}

// failingProfileRepo fails one query of the public profile at a time.
type failingProfileRepo struct {
	*memrepo.Repo
	query string
}

var errProfileQuery = errors.New("database unavailable")

func (r failingProfileRepo) GetUserByFilter(ctx context.Context, filter model.UserFilter) (model.User, error) {
	if r.query == "user" {
		return model.User{}, errProfileQuery
	}
	return r.Repo.GetUserByFilter(ctx, filter)
}

func (r failingProfileRepo) GetFriendshipBetween(ctx context.Context, userID uuid.UUID, otherID uuid.UUID) (model.Friendship, error) {
	if r.query == "friendship" {
		return model.Friendship{}, errProfileQuery
	}
	return r.Repo.GetFriendshipBetween(ctx, userID, otherID)
}

func (r failingProfileRepo) GetUserProfileByFilter(ctx context.Context, filter model.UserProfileFilter) (model.UserProfile, error) {
	if r.query == "profile" {
		return model.UserProfile{}, errProfileQuery
	}
	return r.Repo.GetUserProfileByFilter(ctx, filter)
}

func (r failingProfileRepo) ListVisiblePoseAnalysisSummaries(ctx context.Context, ownerID uuid.UUID, visibilities []model.Visibility, pagination model.Pagination) ([]model.PoseAnalysisSummary, int, error) {
	if r.query == "analyses" {
		return nil, 0, errProfileQuery
	}
	return r.Repo.ListVisiblePoseAnalysisSummaries(ctx, ownerID, visibilities, pagination)
}

func TestPublicProfileAnswers500WhenAQueryFails(t *testing.T) {
	for _, query := range []string{"user", "friendship", "profile", "analyses"} {
		t.Run(query, func(t *testing.T) {
			repo := failingProfileRepo{Repo: memrepo.New(), query: query}
			alice, bob := repo.AddUser("alice"), repo.AddUser("bob")
			api := newTestAPI(t, repo)

			expect(t, api.do(http.MethodGet, "/v1/users/"+bob.String()+"/profile", api.token(alice), nil), http.StatusInternalServerError, nil)
		})
	}
}
