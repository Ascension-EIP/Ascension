// @date 2026-11-14
// @file analysis_events_test.go
// @brief Endpoint tests of the analysis SSE stream: authentication, ownership and SSE headers.
// @project Ascension
// @author DimitriLaPoudre <lou.pellegrino@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package router

import (
	"context"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/testutil/memrepo"
)

// newAnalysis stores a completed video of the user and a pending analysis of it.
func newAnalysis(repo *memrepo.Repo, userID uuid.UUID) model.Analysis {
	video := putCompletedVideo(repo, userID)
	analysis, err := repo.CreateAnalysis(context.Background(), model.Analysis{
		VideoID:    video.ID,
		Type:       model.AnalysisType2D,
		Visibility: model.VisibilityPrivate,
	})
	if err != nil {
		panic(err)
	}
	return analysis
}

// doStream serves GET path with the given token on an already-cancelled context, so the
// handler sends the current status then stops streaming immediately.
func doStream(api *testAPI, path string, token string) *httptest.ResponseRecorder {
	api.t.Helper()

	ctx, cancel := context.WithCancel(context.Background())
	cancel()

	req := httptest.NewRequest(http.MethodGet, path, nil).WithContext(ctx)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}

	rec := httptest.NewRecorder()
	api.engine.ServeHTTP(rec, req)

	return rec
}

func TestAnalysisEventsRequireAuthentication(t *testing.T) {
	api := newTestAPI(t, memrepo.New())
	id := uuid.NewV7().String()

	for _, token := range []string{"", "not-a-jwt"} {
		rec := doStream(api, "/v1/analysis/"+id+"/events", token)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("status = %d, want %d", rec.Code, http.StatusUnauthorized)
		}
	}
}

func TestAnalysisEventsStreamTheOwner(t *testing.T) {
	repo := memrepo.New()
	api := newTestAPI(t, repo)
	userID := uuid.NewV7()
	analysis := newAnalysis(repo, userID)

	rec := doStream(api, "/v1/analysis/"+analysis.ID.String()+"/events", api.token(userID))

	if rec.Code != http.StatusOK {
		t.Fatalf("status = %d, want %d (body: %s)", rec.Code, http.StatusOK, rec.Body.String())
	}
	if got := rec.Header().Get("Content-Type"); !strings.HasPrefix(got, "text/event-stream") {
		t.Errorf("Content-Type = %q, want text/event-stream", got)
	}
	if got := rec.Header().Get("Cache-Control"); got != "no-cache" {
		t.Errorf("Cache-Control = %q, want no-cache", got)
	}
	if got := rec.Header().Get("Connection"); got != "keep-alive" {
		t.Errorf("Connection = %q, want keep-alive", got)
	}
	body := rec.Body.String()
	if !strings.Contains(body, "event:pose_analysis_status") || !strings.Contains(body, `"status":"pending"`) {
		t.Errorf("body = %q, want a pose_analysis_status event carrying the pending analysis", body)
	}
}

func TestAnalysisEventsRejectForeignAnalyses(t *testing.T) {
	repo := memrepo.New()
	api := newTestAPI(t, repo)
	analysis := newAnalysis(repo, uuid.NewV7())
	other := api.token(uuid.NewV7())

	rec := doStream(api, "/v1/analysis/"+analysis.ID.String()+"/events", other)
	if rec.Code != http.StatusNotFound {
		t.Fatalf("status = %d, want %d (body: %s)", rec.Code, http.StatusNotFound, rec.Body.String())
	}
	if strings.Contains(rec.Body.String(), "text/event-stream") {
		t.Error("a foreign analysis must not open a stream")
	}
}

func TestAnalysisEventsAnswerNotFoundForAMissingAnalysis(t *testing.T) {
	api := newTestAPI(t, memrepo.New())

	rec := doStream(api, "/v1/analysis/"+uuid.NewV7().String()+"/events", api.token(uuid.NewV7()))
	if rec.Code != http.StatusNotFound {
		t.Fatalf("status = %d, want %d", rec.Code, http.StatusNotFound)
	}
}