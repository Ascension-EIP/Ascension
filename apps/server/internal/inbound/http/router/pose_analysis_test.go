// @date 2026-11-13
// @file analysis_test.go
// @brief Endpoint tests of POST /v1/analysis and GET /v1/analysis/:id through the real router.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package router

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"testing"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/testutil/memrepo"
)

type analysisBody struct {
	ID         uuid.UUID `json:"id"`
	VideoID    uuid.UUID `json:"video_id"`
	Type       string    `json:"type"`
	Status     string    `json:"status"`
	Visibility string    `json:"visibility"`
	Progress   int16     `json:"progress"`
}

func analysisRequest(videoID uuid.UUID) map[string]any {
	return map[string]any{"video_id": videoID, "type": "2d", "visibility": "friends"}
}

func TestAnalysisEndpointsRequireAuthentication(t *testing.T) {
	id := uuid.NewV7().String()
	routes := []struct{ method, path string }{
		{http.MethodPost, "/v1/analysis"},
		{http.MethodGet, "/v1/analysis/" + id},
	}

	for _, route := range routes {
		t.Run(route.method+" "+route.path, func(t *testing.T) {
			api := newTestAPI(t, memrepo.New())
			expect(t, api.do(route.method, route.path, "", nil), http.StatusUnauthorized, nil)
			expect(t, api.do(route.method, route.path, "not-a-jwt", nil), http.StatusUnauthorized, nil)
		})
	}
}

func TestCreateAndGetAnalysis(t *testing.T) {
	repo := memrepo.New()
	api := newTestAPI(t, repo)
	userID := uuid.NewV7()
	token := api.token(userID)
	video := putCompletedVideo(repo, userID)

	var created analysisBody
	expect(t, api.do(http.MethodPost, "/v1/analysis", token, analysisRequest(video.ID)), http.StatusAccepted, &created)
	if created.VideoID != video.ID || created.Type != "2d" || created.Visibility != "friends" || created.Status != string(model.JobStatusPending) {
		t.Fatalf("created = %+v, want a pending 2d analysis of the video", created)
	}

	published := api.queue.published()
	if len(published) != 1 {
		t.Fatalf("%d jobs published, want 1", len(published))
	}
	var job shared.PoseDetectRequest
	if err := json.Unmarshal(published[0], &job); err != nil {
		t.Fatalf("Unmarshal(job) error = %v", err)
	}
	if job.JobID != created.ID.String() || job.ObjectKey != video.ObjectKey {
		t.Errorf("job = %+v, want the analysis ID and the video object key", job)
	}

	var got analysisBody
	expect(t, api.do(http.MethodGet, "/v1/analysis/"+created.ID.String(), token, nil), http.StatusOK, &got)
	if got != created {
		t.Errorf("GET = %+v, want %+v", got, created)
	}
}

func TestCreatePoseAnalysisInvalidBodies(t *testing.T) {
	videoID := uuid.NewV7()
	tests := []struct {
		name string
		body any
	}{
		{"not json", "{"},
		{"no body", nil},
		{"missing video", map[string]any{"type": "2d", "visibility": "private"}},
		{"missing type", map[string]any{"video_id": videoID, "visibility": "private"}},
		{"missing visibility", map[string]any{"video_id": videoID, "type": "2d"}},
		{"video not a uuid", map[string]any{"video_id": "abc", "type": "2d", "visibility": "private"}},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			api := newTestAPI(t, memrepo.New())
			expect(t, api.do(http.MethodPost, "/v1/analysis", api.token(uuid.NewV7()), tt.body), http.StatusBadRequest, nil)
		})
	}
}

func TestCreatePoseAnalysisQueueFailure(t *testing.T) {
	repo := memrepo.New()
	api := newTestAPI(t, repo)
	userID := uuid.NewV7()
	video := putCompletedVideo(repo, userID)
	api.queue.err = errors.New("broker down")

	expect(t, api.do(http.MethodPost, "/v1/analysis", api.token(userID), analysisRequest(video.ID)), http.StatusInternalServerError, nil)
}

func TestCreatePoseAnalysisRefusesOtherAndPendingVideos(t *testing.T) {
	repo := memrepo.New()
	api := newTestAPI(t, repo)
	userID := uuid.NewV7()
	token := api.token(userID)

	pending := putCompletedVideo(repo, userID)
	pending.Status = model.VideoStatusPending
	repo.PutVideo(pending)
	others := putCompletedVideo(repo, uuid.NewV7())

	for _, videoID := range []uuid.UUID{pending.ID, others.ID, uuid.NewV7()} {
		if rec := api.do(http.MethodPost, "/v1/analysis", token, analysisRequest(videoID)); rec.Code < 400 {
			t.Errorf("analysis of video %v: status = %d, want an error", videoID, rec.Code)
		}
	}
	if got := len(api.queue.published()); got != 0 {
		t.Errorf("%d jobs published, want 0", got)
	}
}

func TestCreatePoseAnalysisErrorStatuses(t *testing.T) {
	knownBug(t, "TriggerPoseAnalysis errors are not mapped: invalid type 500 (want 422), pending video 500 (want 409), other user's video 500 (want 404)")

	repo := memrepo.New()
	api := newTestAPI(t, repo)
	userID := uuid.NewV7()
	token := api.token(userID)
	video := putCompletedVideo(repo, userID)

	body := analysisRequest(video.ID)
	body["type"] = "4d"
	expect(t, api.do(http.MethodPost, "/v1/analysis", token, body), http.StatusUnprocessableEntity, nil)

	pending := putCompletedVideo(repo, userID)
	pending.Status = model.VideoStatusPending
	repo.PutVideo(pending)
	expect(t, api.do(http.MethodPost, "/v1/analysis", token, analysisRequest(pending.ID)), http.StatusConflict, nil)

	others := putCompletedVideo(repo, uuid.NewV7())
	expect(t, api.do(http.MethodPost, "/v1/analysis", token, analysisRequest(others.ID)), http.StatusNotFound, nil)
}

func TestGetAnalysisInvalidID(t *testing.T) {
	api := newTestAPI(t, memrepo.New())
	token := api.token(uuid.NewV7())

	expect(t, api.do(http.MethodGet, "/v1/analysis/not-a-uuid", token, nil), http.StatusBadRequest, nil)
}

func TestGetUnknownAnalysis(t *testing.T) {
	api := newTestAPI(t, memrepo.New())
	expect(t, api.do(http.MethodGet, "/v1/analysis/"+uuid.NewV7().String(), api.token(uuid.NewV7()), nil), http.StatusNotFound, nil)
}

func TestAnalysisAccess(t *testing.T) {
	repo := memrepo.New()
	testAnalysisAccess(t, socialFixture{
		repo:       repo,
		createUser: func(_ *testing.T, username string) uuid.UUID { return repo.AddUser(username) },
		block:      func(_ *testing.T, requesterID, addresseeID uuid.UUID) { repo.BlockPair(requesterID, addresseeID) },
	})
}

// testAnalysisAccess reads bob's analyses as every kind of viewer: memrepo in the unit
// test, PostgreSQL in the integration test.
func testAnalysisAccess(t *testing.T, fx socialFixture) {
	t.Helper()

	ctx := context.Background()
	bob := fx.createUser(t, "bob")
	friend, pending := fx.createUser(t, "friend"), fx.createUser(t, "pending")
	stranger, blocked := fx.createUser(t, "stranger"), fx.createUser(t, "blocked")

	request, err := fx.repo.CreateFriendRequest(ctx, friend, bob)
	if err != nil {
		t.Fatalf("CreateFriendRequest() error = %v", err)
	}
	if _, err := fx.repo.AcceptFriendRequest(ctx, request.ID, bob); err != nil {
		t.Fatalf("AcceptFriendRequest() error = %v", err)
	}
	if _, err := fx.repo.CreateFriendRequest(ctx, pending, bob); err != nil {
		t.Fatalf("CreateFriendRequest() error = %v", err)
	}
	fx.block(t, bob, blocked)

	private := addAnalysis(t, fx.repo, bob, model.VisibilityPrivate)
	friendsOnly := addAnalysis(t, fx.repo, bob, model.VisibilityFriends)
	public := addAnalysis(t, fx.repo, bob, model.VisibilityPublic)

	const ok, hidden = http.StatusOK, http.StatusNotFound
	tests := []struct {
		name                         string
		viewer                       uuid.UUID
		private, friendsOnly, public int
	}{
		{"owner", bob, ok, ok, ok},
		{"friend", friend, hidden, ok, ok},
		{"pending request", pending, hidden, hidden, ok},
		{"stranger", stranger, hidden, hidden, ok},
		{"blocked", blocked, hidden, hidden, hidden},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			api := newTestAPI(t, fx.repo) // /v1/analysis allows 10 requests per minute.
			token := api.token(tt.viewer)

			unknown := api.do(http.MethodGet, "/v1/analysis/"+uuid.NewV7().String(), token, nil)
			expect(t, unknown, http.StatusNotFound, nil)

			for id, want := range map[uuid.UUID]int{private: tt.private, friendsOnly: tt.friendsOnly, public: tt.public} {
				rec := api.do(http.MethodGet, "/v1/analysis/"+id.String(), token, nil)
				expect(t, rec, want, nil)
				// A hidden analysis must look exactly like an unknown one.
				if want == hidden && rec.Body.String() != unknown.Body.String() {
					t.Errorf("body = %s, want the one of an unknown analysis: %s", rec.Body, unknown.Body)
				}
			}
		})
	}
}

func TestGetAnalysisAnswers500WhenTheFriendshipQueryFails(t *testing.T) {
	repo := failingProfileRepo{Repo: memrepo.New(), query: "friendship"}
	alice, bob := repo.AddUser("alice"), repo.AddUser("bob")
	id := addAnalysis(t, repo, bob, model.VisibilityPublic)
	api := newTestAPI(t, repo)

	expect(t, api.do(http.MethodGet, "/v1/analysis/"+id.String(), api.token(alice), nil), http.StatusInternalServerError, nil)
}
