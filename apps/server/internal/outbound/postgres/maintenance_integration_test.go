// @date 2026-11-14
// @file maintenance_integration_test.go
// @brief Integration tests of the queries behind the cron jobs and the video list: stale analyses, expired videos and old quota usage.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package postgres_test

import (
	"context"
	"errors"
	"testing"
	"time"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/service"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/setup/config"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/testutil/pgtest"
)

func createAnalysis(t *testing.T, db pgtest.DB, videoID uuid.UUID) model.PoseAnalysis {
	t.Helper()

	analysis, err := db.Repo.CreatePoseAnalysis(context.Background(), model.PoseAnalysis{
		VideoID: videoID, Type: model.AnalysisType2D, Visibility: model.VisibilityPrivate,
	})
	if err != nil {
		t.Fatalf("CreatePoseAnalysis() error = %v", err)
	}

	return analysis
}

func TestPoseAnalysisRepositoryListUpdateDelete(t *testing.T) {
	ctx := context.Background()
	db := pgtest.Open(t)
	repo := db.Repo
	userID := db.CreateUser(t)

	pending := []model.PoseAnalysis{
		createAnalysis(t, db, db.CreateVideo(t, userID, nil)),
		createAnalysis(t, db, db.CreateVideo(t, userID, nil)),
	}
	running := createAnalysis(t, db, db.CreateVideo(t, userID, nil))
	if _, err := repo.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: running.ID, Status: new(model.JobStatusRunning)}); err != nil {
		t.Fatalf("UpdatePoseAnalysis(running) error = %v", err)
	}

	listed, err := repo.ListPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{Status: new(model.JobStatusPending)}, model.Pagination{})
	if err != nil {
		t.Fatalf("ListPoseAnalysisByFilter(pending) error = %v", err)
	}
	if len(listed) != len(pending) {
		t.Fatalf("ListPoseAnalysisByFilter(pending) = %d analyses, want %d", len(listed), len(pending))
	}
	for _, analysis := range listed {
		if analysis.Status != model.JobStatusPending {
			t.Errorf("listed analysis %v has status %q, want pending", analysis.ID, analysis.Status)
		}
	}

	page, err := repo.ListPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{}, model.Pagination{Limit: 2, Offset: 1})
	if err != nil {
		t.Fatalf("ListPoseAnalysisByFilter(limit 2, offset 1) error = %v", err)
	}
	if len(page) != 2 {
		t.Errorf("ListPoseAnalysisByFilter(limit 2, offset 1) = %d analyses, want 2 of 3", len(page))
	}

	failed, err := repo.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{
		ID: pending[0].ID, Status: new(model.JobStatusFailed), Error: new(new("Job processing timed out")),
	})
	if err != nil {
		t.Fatalf("UpdatePoseAnalysis(failed) error = %v", err)
	}
	if failed.Status != model.JobStatusFailed || failed.Error == nil || *failed.Error != "Job processing timed out" {
		t.Errorf("UpdatePoseAnalysis(failed) = status %q, error %v", failed.Status, failed.Error)
	}

	if _, err := repo.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: pending[1].ID}); !errors.Is(err, model.ErrNotFound) {
		t.Errorf("UpdatePoseAnalysis(no field) error = %v, want ErrNotFound", err)
	}
	if _, err := repo.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: uuid.NewV7(), Progress: new(int16(10))}); !errors.Is(err, model.ErrNotFound) {
		t.Errorf("UpdatePoseAnalysis(unknown) error = %v, want ErrNotFound", err)
	}

	if err := repo.DeletePoseAnalysis(ctx, pending[1].ID); err != nil {
		t.Fatalf("DeletePoseAnalysis() error = %v", err)
	}
	if _, err := repo.GetPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{ID: &pending[1].ID}); !errors.Is(err, model.ErrNotFound) {
		t.Errorf("GetPoseAnalysisByFilter(deleted) error = %v, want ErrNotFound", err)
	}
	if err := repo.DeletePoseAnalysis(ctx, uuid.NewV7()); err != nil {
		t.Errorf("DeletePoseAnalysis(unknown) error = %v, want nil", err)
	}
}

func TestPoseAnalysisStaleDetectionOnPostgres(t *testing.T) {
	ctx := context.Background()
	db := pgtest.Open(t)
	repo := db.Repo
	userID := db.CreateUser(t)

	stale := createAnalysis(t, db, db.CreateVideo(t, userID, nil))
	recent := createAnalysis(t, db, db.CreateVideo(t, userID, nil))
	staleRunning := createAnalysis(t, db, db.CreateVideo(t, userID, nil))
	old := time.Now().Add(-20 * time.Minute)
	if _, err := repo.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: stale.ID, CreatedAt: &old}); err != nil {
		t.Fatalf("backdate stale analysis: %v", err)
	}
	if _, err := repo.UpdatePoseAnalysis(ctx, model.PoseAnalysisPartial{ID: staleRunning.ID, Status: new(model.JobStatusRunning), CreatedAt: &old}); err != nil {
		t.Fatalf("backdate running analysis: %v", err)
	}

	poseAnalysisS := service.NewPoseAnalysisService(config.StorageConfig{}, repo, repo, repo, nil)
	if err := poseAnalysisS.PoseAnalysisStaleDetection(ctx); err != nil {
		t.Fatalf("PoseAnalysisStaleDetection() error = %v", err)
	}

	want := map[uuid.UUID]model.JobStatus{
		stale.ID:        model.JobStatusFailed,
		recent.ID:       model.JobStatusPending,
		staleRunning.ID: model.JobStatusRunning,
	}
	for id, status := range want {
		got, err := repo.GetPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{ID: &id})
		if err != nil {
			t.Fatalf("GetPoseAnalysisByFilter(%v) error = %v", id, err)
		}
		if got.Status != status {
			t.Errorf("analysis %v status = %q, want %q", id, got.Status, status)
		}
	}

	timedOut, err := repo.GetPoseAnalysisByFilter(ctx, model.PoseAnalysisFilter{ID: &stale.ID})
	if err != nil {
		t.Fatal(err)
	}
	if timedOut.Error == nil || *timedOut.Error != "Job processing timed out" {
		t.Errorf("stale analysis error = %v, want the timeout message", timedOut.Error)
	}
}

func TestListVideosByFilter(t *testing.T) {
	ctx := context.Background()
	db := pgtest.Open(t)
	repo := db.Repo
	userID, otherID := db.CreateUser(t), db.CreateUser(t)
	for range 3 {
		db.CreateVideo(t, userID, nil)
	}
	db.CreateVideo(t, otherID, nil)

	mine, err := repo.ListVideosByFilter(ctx, model.VideoFilter{UserID: &userID}, model.Pagination{})
	if err != nil {
		t.Fatalf("ListVideosByFilter(user) error = %v", err)
	}
	if len(mine) != 3 {
		t.Fatalf("ListVideosByFilter(user) = %d videos, want 3", len(mine))
	}
	for _, video := range mine {
		if video.UserID != userID {
			t.Errorf("video %v of user %v listed, want only %v", video.ID, video.UserID, userID)
		}
	}

	page, err := repo.ListVideosByFilter(ctx, model.VideoFilter{UserID: &userID}, model.Pagination{Limit: 2, Offset: 2})
	if err != nil {
		t.Fatalf("ListVideosByFilter(limit 2, offset 2) error = %v", err)
	}
	if len(page) != 1 {
		t.Errorf("ListVideosByFilter(limit 2, offset 2) = %d videos, want the last 1", len(page))
	}

	pending, err := repo.ListVideosByFilter(ctx, model.VideoFilter{UserID: &userID, Status: new(model.VideoStatusPending)}, model.Pagination{})
	if err != nil {
		t.Fatalf("ListVideosByFilter(pending) error = %v", err)
	}
	if len(pending) != 0 {
		t.Errorf("ListVideosByFilter(pending) = %d videos, want 0", len(pending))
	}
}

// insertVideo inserts a video with the given status, upload deadline, retention flag and age.
func insertVideo(t *testing.T, db pgtest.DB, userID uuid.UUID, status model.VideoStatus, uploadExpiresAt *time.Time, retained bool, createdAt time.Time) uuid.UUID {
	t.Helper()

	var id uuid.UUID
	if err := db.Repo.Pool.QueryRow(context.Background(),
		"INSERT INTO videos (user_id, object_key, status, content_type, upload_url_expires_at, retained, created_at) VALUES ($1, $2, $3, 'video/mp4', $4, $5, $6) RETURNING id",
		userID, userID.String()+"/"+uuid.NewV7().String()+".mp4", status, uploadExpiresAt, retained, createdAt,
	).Scan(&id); err != nil {
		t.Fatalf("insert video: %v", err)
	}

	return id
}

func videoExists(t *testing.T, db pgtest.DB, id uuid.UUID) bool {
	t.Helper()

	var exists bool
	if err := db.Repo.Pool.QueryRow(context.Background(), "SELECT EXISTS (SELECT 1 FROM videos WHERE id = $1)", id).Scan(&exists); err != nil {
		t.Fatal(err)
	}

	return exists
}

func TestDeleteVideosUploadExpired(t *testing.T) {
	db := pgtest.Open(t)
	userID := db.CreateUser(t)
	now := time.Now()
	past, future := now.Add(-time.Hour), now.Add(time.Hour)

	expired := insertVideo(t, db, userID, model.VideoStatusPending, &past, false, now)
	stillOpen := insertVideo(t, db, userID, model.VideoStatusPending, &future, false, now)
	completed := insertVideo(t, db, userID, model.VideoStatusCompleted, &past, false, now)

	if err := db.Repo.DeleteVideosUploadExpired(context.Background()); err != nil {
		t.Fatalf("DeleteVideosUploadExpired() error = %v", err)
	}

	for id, want := range map[uuid.UUID]bool{expired: false, stillOpen: true, completed: true} {
		if got := videoExists(t, db, id); got != want {
			t.Errorf("video %v exists = %v, want %v", id, got, want)
		}
	}
}

func TestDeleteVideosExpired(t *testing.T) {
	db := pgtest.Open(t)
	userID := db.CreateUser(t)
	now := time.Now()
	old := now.Add(-2 * time.Hour)

	expired := insertVideo(t, db, userID, model.VideoStatusCompleted, nil, false, old)
	retained := insertVideo(t, db, userID, model.VideoStatusCompleted, nil, true, old)
	recent := insertVideo(t, db, userID, model.VideoStatusCompleted, nil, false, now)
	pending := insertVideo(t, db, userID, model.VideoStatusPending, nil, false, old)

	if err := db.Repo.DeleteVideosExpired(context.Background(), time.Hour); err != nil {
		t.Fatalf("DeleteVideosExpired() error = %v", err)
	}

	for id, want := range map[uuid.UUID]bool{expired: false, retained: true, recent: true, pending: true} {
		if got := videoExists(t, db, id); got != want {
			t.Errorf("video %v exists = %v, want %v", id, got, want)
		}
	}
}

func TestDeleteOldQuotaUsage(t *testing.T) {
	ctx := context.Background()
	db := pgtest.Open(t)
	userID := db.CreateUser(t)

	// Months relative to the current one: the query keeps the last 24 months and the current one.
	months := map[int]bool{-25: false, -24: true, -1: true, 0: true}
	for offset := range months {
		if _, err := db.Repo.Pool.Exec(ctx,
			"INSERT INTO quota_usages (user_id, period_start) VALUES ($1, (DATE_TRUNC('month', NOW()) + make_interval(months => $2))::DATE)",
			userID, offset,
		); err != nil {
			t.Fatalf("insert quota usage %d: %v", offset, err)
		}
	}

	if err := db.Repo.DeleteOldQuotaUsage(ctx); err != nil {
		t.Fatalf("DeleteOldQuotaUsage() error = %v", err)
	}

	for offset, want := range months {
		var exists bool
		if err := db.Repo.Pool.QueryRow(ctx,
			"SELECT EXISTS (SELECT 1 FROM quota_usages WHERE user_id = $1 AND period_start = (DATE_TRUNC('month', NOW()) + make_interval(months => $2))::DATE)",
			userID, offset,
		).Scan(&exists); err != nil {
			t.Fatal(err)
		}
		if exists != want {
			t.Errorf("quota usage of month %+d exists = %v, want %v", offset, exists, want)
		}
	}
}

func createAdvice(t *testing.T, db pgtest.DB, videoID uuid.UUID) model.Advice {
	t.Helper()

	advice, err := db.Repo.CreateAdvice(context.Background(), videoID)
	if err != nil {
		t.Fatalf("CreateAdvice() error = %v", err)
	}

	return advice
}

func TestAdviceRepositoryListUpdateDelete(t *testing.T) {
	ctx := context.Background()
	db := pgtest.Open(t)
	repo := db.Repo
	userID := db.CreateUser(t)

	video1 := db.CreateVideo(t, userID, nil)
	video2 := db.CreateVideo(t, userID, nil)
	video3 := db.CreateVideo(t, userID, nil)

	pending := []model.Advice{
		createAdvice(t, db, video1),
		createAdvice(t, db, video2),
	}
	running := createAdvice(t, db, video3)
	if _, err := repo.UpdateAdvice(ctx, model.AdvicePartial{ID: running.ID, Status: new(model.JobStatusRunning)}); err != nil {
		t.Fatalf("UpdateAdvice(running) error = %v", err)
	}

	got, err := repo.GetAdviceByFilter(ctx, model.AdviceFilter{ID: &running.ID})
	if err != nil {
		t.Fatalf("GetAdviceByFilter(running) error = %v", err)
	}
	if got.Status != model.JobStatusRunning {
		t.Errorf("got.Status = %v, want running", got.Status)
	}

	listed, err := repo.ListAdviceByFilter(ctx, model.AdviceFilter{Status: new(model.JobStatusPending)}, model.Pagination{Limit: 10, Offset: 0})
	if err != nil {
		t.Fatalf("ListAdviceByFilter(pending) error = %v", err)
	}
	if len(listed) != len(pending) {
		t.Fatalf("ListAdviceByFilter(pending) = %d advices, want %d", len(listed), len(pending))
	}

	if _, err := repo.UpdateAdvice(ctx, model.AdvicePartial{ID: running.ID}); !errors.Is(err, model.ErrNotFound) {
		t.Errorf("UpdateAdvice(empty) error = %v, want ErrNotFound", err)
	}

	if err := repo.DeleteAdvice(ctx, running.ID); err != nil {
		t.Fatalf("DeleteAdvice() error = %v", err)
	}
	if _, err := repo.GetAdviceByFilter(ctx, model.AdviceFilter{ID: &running.ID}); !errors.Is(err, model.ErrNotFound) {
		t.Errorf("GetAdviceByFilter(deleted) error = %v, want ErrNotFound", err)
	}
}
