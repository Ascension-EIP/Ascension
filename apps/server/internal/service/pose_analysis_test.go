// @date 2026-11-13
// @file analysis_test.go
// @brief Unit tests of the analysis job sent to the AI worker.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package service

import (
	"context"
	"encoding/json"
	"errors"
	"testing"
	"time"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/setup/config"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/shared"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/testutil/memrepo"
)

// recordingQueue keeps the bodies of the published jobs.
type recordingQueue struct {
	bodies [][]byte
	err    error
}

func (q *recordingQueue) PublishPoseDetectRequested(_ context.Context, req shared.PoseDetectRequest) error {
	if q.err != nil {
		return q.err
	}
	body, _ := json.Marshal(req)
	q.bodies = append(q.bodies, body)
	return nil
}

func TestTriggerAnalysisPublishesThePoseDetectRequest(t *testing.T) {
	repo := memrepo.New()
	queue := &recordingQueue{}
	s := NewPoseAnalysisService(config.StorageConfig{}, repo, repo, repo, queue)
	userID := uuid.NewV7()
	video := model.Video{ID: uuid.NewV7(), UserID: userID, ObjectKey: "user/video.mp4", Status: model.VideoStatusCompleted}
	repo.PutVideo(video)

	analysis, err := s.TriggerPoseAnalysis(context.Background(), userID, model.PoseAnalysisConfig{VideoID: video.ID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate})
	if err != nil {
		t.Fatalf("TriggerPoseAnalysis() error = %v", err)
	}

	if len(queue.bodies) != 1 {
		t.Fatalf("published %d jobs, want 1", len(queue.bodies))
	}
	var got shared.PoseDetectRequest
	if err := json.Unmarshal(queue.bodies[0], &got); err != nil {
		t.Fatalf("job body is not JSON: %v", err)
	}
	want := shared.PoseDetectRequest{JobID: analysis.ID.String(), ObjectKey: "user/video.mp4"}
	if got != want {
		t.Errorf("job body = %+v, want %+v", got, want)
	}
}

func TestTriggerAnalysisFailsWhenTheJobCannotBePublished(t *testing.T) {
	repo := memrepo.New()
	s := NewPoseAnalysisService(config.StorageConfig{}, repo, repo, repo, &recordingQueue{err: errors.New("broker down")})
	userID := uuid.NewV7()
	video := model.Video{ID: uuid.NewV7(), UserID: userID, ObjectKey: "k.mp4", Status: model.VideoStatusCompleted}
	repo.PutVideo(video)

	if _, err := s.TriggerPoseAnalysis(context.Background(), userID, model.PoseAnalysisConfig{VideoID: video.ID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate}); err == nil {
		t.Error("TriggerPoseAnalysis() error = nil, want the publish error")
	}
}

func TestJobStatusValidate(t *testing.T) {
	for _, status := range []model.JobStatus{"pending", "started", "running", "success", "failed"} {
		if err := status.Validate(); err != nil {
			t.Errorf("JobStatus(%q).Validate() = %v, want nil", status, err)
		}
	}
	for _, status := range []model.JobStatus{"processing", "generating_hints", "completed", ""} {
		if err := status.Validate(); err == nil {
			t.Errorf("JobStatus(%q).Validate() = nil, want an error", status)
		}
	}
}

// failingAnalysisRepo is a memrepo whose analysis listing and update fail.
type failingAnalysisRepo struct {
	*memrepo.Repo
}

func (failingAnalysisRepo) ListPoseAnalysisByFilter(context.Context, model.PoseAnalysisFilter, model.Pagination) ([]model.PoseAnalysis, error) {
	return nil, errRepo
}

func (failingAnalysisRepo) ListPoseAnalysisSummariesByUserID(context.Context, uuid.UUID, model.Pagination) ([]model.PoseAnalysisSummary, int, error) {
	return nil, 0, errRepo
}

func (failingAnalysisRepo) CreatePoseAnalysis(context.Context, model.PoseAnalysis) (model.PoseAnalysis, error) {
	return model.PoseAnalysis{}, errRepo
}

// failingAnalysisUpdateRepo is a memrepo whose analysis update fails.
type failingAnalysisUpdateRepo struct {
	*memrepo.Repo
}

func (failingAnalysisUpdateRepo) UpdatePoseAnalysis(context.Context, model.PoseAnalysisPartial) (model.PoseAnalysis, error) {
	return model.PoseAnalysis{}, errRepo
}

func TestTriggerAnalysisRejects(t *testing.T) {
	ctx := context.Background()
	userID := uuid.NewV7()
	completed := model.Video{ID: uuid.NewV7(), UserID: userID, ObjectKey: "k.mp4", Status: model.VideoStatusCompleted}
	pending := model.Video{ID: uuid.NewV7(), UserID: userID, ObjectKey: "p.mp4", Status: model.VideoStatusPending}

	tests := []struct {
		name    string
		userID  uuid.UUID
		config  model.PoseAnalysisConfig
		wantErr error
	}{
		{"an unknown type", userID, model.PoseAnalysisConfig{VideoID: completed.ID, Type: "4d", Visibility: model.VisibilityPrivate}, nil},
		{"an unknown visibility", userID, model.PoseAnalysisConfig{VideoID: completed.ID, Type: model.AnalysisType2D, Visibility: "everyone"}, nil},
		{"an unknown video", userID, model.PoseAnalysisConfig{VideoID: uuid.NewV7(), Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate}, model.ErrNotFound},
		{"the video of another user", uuid.NewV7(), model.PoseAnalysisConfig{VideoID: completed.ID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate}, model.ErrNotFound},
		{"a video still uploading", userID, model.PoseAnalysisConfig{VideoID: pending.ID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate}, model.ErrVideoUploading},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			repo := memrepo.New()
			repo.PutVideo(completed)
			repo.PutVideo(pending)
			queue := &recordingQueue{}
			s := NewPoseAnalysisService(config.StorageConfig{}, repo, repo, repo, queue)

			_, err := s.TriggerPoseAnalysis(ctx, tt.userID, tt.config)
			if err == nil || (tt.wantErr != nil && !errors.Is(err, tt.wantErr)) {
				t.Fatalf("TriggerPoseAnalysis() error = %v, want %v", err, tt.wantErr)
			}
			if len(queue.bodies) != 0 {
				t.Errorf("published %d jobs, want none", len(queue.bodies))
			}
		})
	}

	t.Run("forwards the creation error", func(t *testing.T) {
		repo := memrepo.New()
		repo.PutVideo(completed)
		queue := &recordingQueue{}
		s := NewPoseAnalysisService(config.StorageConfig{}, failingAnalysisRepo{repo}, repo, repo, queue)

		if _, err := s.TriggerPoseAnalysis(ctx, userID, model.PoseAnalysisConfig{VideoID: completed.ID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate}); !errors.Is(err, errRepo) {
			t.Errorf("TriggerPoseAnalysis() error = %v, want %v", err, errRepo)
		}
		if len(queue.bodies) != 0 {
			t.Errorf("published %d jobs, want none", len(queue.bodies))
		}
	})
}

func TestTriggerAnalysisStoresAPendingAnalysis(t *testing.T) {
	repo := memrepo.New()
	s := NewPoseAnalysisService(config.StorageConfig{}, repo, repo, repo, &recordingQueue{})
	userID := uuid.NewV7()
	video := model.Video{ID: uuid.NewV7(), UserID: userID, ObjectKey: "k.mp4", Status: model.VideoStatusCompleted}
	repo.PutVideo(video)

	analysis, err := s.TriggerPoseAnalysis(context.Background(), userID, model.PoseAnalysisConfig{VideoID: video.ID, Type: model.AnalysisType3D, Visibility: model.VisibilityPublic})
	if err != nil {
		t.Fatalf("TriggerPoseAnalysis() error = %v", err)
	}

	stored, err := s.GetPoseAnalysisByID(context.Background(), userID, analysis.ID)
	if err != nil {
		t.Fatalf("GetPoseAnalysisByID() error = %v", err)
	}
	if stored.VideoID != video.ID || stored.Type != model.AnalysisType3D || stored.Visibility != model.VisibilityPublic || stored.Status != model.JobStatusPending {
		t.Errorf("stored = %+v, want a pending 3d public analysis of the video", stored)
	}
	if _, err := s.GetPoseAnalysisByID(context.Background(), userID, uuid.NewV7()); !errors.Is(err, model.ErrAnalysisNotFound) {
		t.Errorf("GetPoseAnalysisByID(unknown) error = %v, want ErrAnalysisNotFound", err)
	}
}

func TestListAnalysesPage(t *testing.T) {
	ctx := context.Background()
	repo := memrepo.New()
	s := NewPoseAnalysisService(config.StorageConfig{}, repo, repo, repo, &recordingQueue{})
	userID := uuid.NewV7()
	for range 3 {
		video := model.Video{ID: uuid.NewV7(), UserID: userID, ObjectKey: "k.mp4", Status: model.VideoStatusCompleted}
		repo.PutVideo(video)
		if _, err := s.TriggerPoseAnalysis(ctx, userID, model.PoseAnalysisConfig{VideoID: video.ID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate}); err != nil {
			t.Fatalf("TriggerPoseAnalysis() error = %v", err)
		}
	}

	pagination := model.Pagination{Limit: 2, Offset: 0}
	page, err := s.ListPoseAnalyses(ctx, userID, pagination)
	if err != nil {
		t.Fatalf("ListPoseAnalyses() error = %v", err)
	}
	if len(page.Analyses) != 2 || page.Total != 3 || page.Pagination != pagination {
		t.Errorf("page = (%d analyses, total %d, %+v), want (2, 3, %+v)", len(page.Analyses), page.Total, page.Pagination, pagination)
	}

	failing := NewPoseAnalysisService(config.StorageConfig{}, failingAnalysisRepo{repo}, repo, repo, &recordingQueue{})
	if _, err := failing.ListPoseAnalyses(ctx, userID, pagination); !errors.Is(err, errRepo) {
		t.Errorf("ListPoseAnalyses() error = %v, want %v", err, errRepo)
	}
}

func TestPoseAnalysisStaleDetection(t *testing.T) {
	ctx := context.Background()
	repo := memrepo.New()
	s := NewPoseAnalysisService(config.StorageConfig{}, repo, repo, repo, &recordingQueue{})
	video := model.Video{ID: uuid.NewV7(), UserID: uuid.NewV7(), Status: model.VideoStatusCompleted}
	repo.PutVideo(video)

	create := func(createdAt time.Time, status model.JobStatus) uuid.UUID {
		t.Helper()
		repo.SetNow(func() time.Time { return createdAt })
		analysis, err := repo.CreatePoseAnalysis(ctx, model.PoseAnalysis{VideoID: video.ID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate})
		if err != nil {
			t.Fatalf("CreatePoseAnalysis() error = %v", err)
		}
		if status != model.JobStatusPending {
			if _, err := repo.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: analysis.ID, Status: &status}); err != nil {
				t.Fatalf("UpdatePoseAnalysis() error = %v", err)
			}
		}
		return analysis.ID
	}
	now := time.Now()
	stale := create(now.Add(-16*time.Minute), model.JobStatusPending)
	recent := create(now.Add(-time.Minute), model.JobStatusPending)
	oldRunning := create(now.Add(-time.Hour), model.JobStatusRunning)
	repo.SetNow(time.Now)

	if err := s.PoseAnalysisStaleDetection(ctx); err != nil {
		t.Fatalf("PoseAnalysisStaleDetection() error = %v", err)
	}

	want := map[uuid.UUID]model.JobStatus{stale: model.JobStatusFailed, recent: model.JobStatusPending, oldRunning: model.JobStatusRunning}
	for id, status := range want {
		analysis, err := s.GetPoseAnalysisByID(ctx, video.UserID, id)
		if err != nil {
			t.Fatalf("GetPoseAnalysisByID() error = %v", err)
		}
		if analysis.Status != status {
			t.Errorf("analysis %v status = %q, want %q", id, analysis.Status, status)
		}
	}
	failed, _ := s.GetPoseAnalysisByID(ctx, video.UserID, stale)
	if failed.Error == nil || *failed.Error != "Job processing timed out" {
		t.Errorf("Error = %v, want the timeout message", failed.Error)
	}

	t.Run("forwards the listing error", func(t *testing.T) {
		failing := NewPoseAnalysisService(config.StorageConfig{}, failingAnalysisRepo{repo}, repo, repo, &recordingQueue{})
		if err := failing.PoseAnalysisStaleDetection(ctx); !errors.Is(err, errRepo) {
			t.Errorf("PoseAnalysisStaleDetection() error = %v, want %v", err, errRepo)
		}
	})

	t.Run("joins the update errors", func(t *testing.T) {
		create(now.Add(-20*time.Minute), model.JobStatusPending)
		create(now.Add(-30*time.Minute), model.JobStatusPending)
		repo.SetNow(time.Now)

		failing := NewPoseAnalysisService(config.StorageConfig{}, failingAnalysisUpdateRepo{repo}, repo, repo, &recordingQueue{})
		err := failing.PoseAnalysisStaleDetection(ctx)
		if !errors.Is(err, errRepo) {
			t.Fatalf("PoseAnalysisStaleDetection() error = %v, want %v", err, errRepo)
		}
		if joined, ok := err.(interface{ Unwrap() []error }); !ok || len(joined.Unwrap()) != 2 {
			t.Errorf("error = %v, want one error per stale analysis", err)
		}
	})
}
