// @date 2026-11-13
// @file pose_analysis.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package postgres

import (
	"context"
	"fmt"
	"strings"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/outbound/postgres/dto"
	"github.com/jackc/pgx/v5"
)

func (r *PostgresRepository) CreatePoseAnalysis(ctx context.Context, analysis model.PoseAnalysis) (model.PoseAnalysis, error) {
	tx := r.getTx(ctx)

	rows, err := tx.Query(ctx,
		"INSERT INTO pose_analyses (video_id, type, visibility) VALUES ($1, $2, $3) RETURNING *",
		analysis.VideoID, analysis.Type, analysis.Visibility)
	if err != nil {
		return model.PoseAnalysis{}, dto.Error(err)
	}

	dbAnalysis, err := pgx.CollectExactlyOneRow(rows, pgx.RowToStructByName[dto.PoseAnalysis])
	if err != nil {
		return model.PoseAnalysis{}, dto.Error(err)
	}

	return dbAnalysis.ToPoseAnalysis(), nil

}

func analysisFilterQuery(filter model.PoseAnalysisFilter) (string, []any) {
	setParts := []string{}
	args := []any{}

	setArg(&setParts, &args, "id", filter.ID)
	setArg(&setParts, &args, "video_id", filter.VideoID)
	setArg(&setParts, &args, "type", filter.Type)
	setArg(&setParts, &args, "status", filter.Status)
	setArg(&setParts, &args, "error", filter.Error)

	query := "SELECT * FROM pose_analyses"
	if len(setParts) > 0 {
		query += " WHERE " + strings.Join(setParts, " AND ")
	}
	query += " ORDER BY created_at"

	return query, args
}

func (r *PostgresRepository) GetPoseAnalysisByFilter(ctx context.Context, filter model.PoseAnalysisFilter) (model.PoseAnalysis, error) {
	query, args := analysisFilterQuery(filter)
	query += " LIMIT 1"

	tx := r.getTx(ctx)
	rows, err := tx.Query(ctx, query, args...)
	if err != nil {
		return model.PoseAnalysis{}, dto.Error(err)
	}

	dbAnalysis, err := pgx.CollectExactlyOneRow(rows, pgx.RowToStructByName[dto.PoseAnalysis])
	if err != nil {
		return model.PoseAnalysis{}, dto.Error(err)
	}

	return dbAnalysis.ToPoseAnalysis(), nil
}

func (r *PostgresRepository) ListPoseAnalysisByFilter(ctx context.Context, filter model.PoseAnalysisFilter, pagination model.Pagination) ([]model.PoseAnalysis, error) {
	query, args := analysisFilterQuery(filter)
	if pagination.Limit != 0 {
		query += fmt.Sprintf(" LIMIT %d", pagination.Limit)
	}
	if pagination.Offset != 0 {
		query += fmt.Sprintf(" OFFSET %d", pagination.Offset)
	}

	tx := r.getTx(ctx)
	rows, err := tx.Query(ctx, query, args...)
	if err != nil {
		return []model.PoseAnalysis{}, dto.Error(err)
	}

	dbAnalyses, err := pgx.CollectRows(rows, pgx.RowToStructByName[dto.PoseAnalysis])
	if err != nil {
		return []model.PoseAnalysis{}, dto.Error(err)
	}

	return dto.PoseAnalysesToPoseAnalyses(dbAnalyses), nil
}

// analysisSummaryColumns are the columns of dto.PoseAnalysisSummary, read from pose_analyses a joined with videos v.
const analysisSummaryColumns = "a.id, a.video_id, v.climbing_session_id, a.type, a.status, a.visibility, a.progress, a.started_at, a.completed_at, a.created_at"

// ListPoseAnalysisSummariesByClimbingSessionID lists the analyses of the session's videos, newest first.
// The result, advice, hints and error payloads are not read.
func (r *PostgresRepository) ListPoseAnalysisSummariesByClimbingSessionID(ctx context.Context, climbingSessionID uuid.UUID) ([]model.PoseAnalysisSummary, error) {
	tx := r.getTx(ctx)

	rows, err := tx.Query(ctx,
		"SELECT "+analysisSummaryColumns+" FROM pose_analyses a JOIN videos v ON v.id = a.video_id WHERE v.climbing_session_id = $1 ORDER BY a.created_at DESC, a.id DESC",
		climbingSessionID)
	if err != nil {
		return nil, dto.Error(err)
	}

	dbSummaries, err := pgx.CollectRows(rows, pgx.RowToStructByName[dto.PoseAnalysisSummary])
	if err != nil {
		return nil, dto.Error(err)
	}

	return dto.PoseAnalysisSummariesToPoseAnalysisSummaries(dbSummaries), nil
}

// ListPoseAnalysisSummariesByUserID returns one page of the analyses of the user's videos, newest
// first, and the total number of analyses the user has.
func (r *PostgresRepository) ListPoseAnalysisSummariesByUserID(ctx context.Context, userID uuid.UUID, pagination model.Pagination) ([]model.PoseAnalysisSummary, int, error) {
	tx := r.getTx(ctx)

	var total int
	if err := tx.QueryRow(ctx,
		"SELECT COUNT(*) FROM pose_analyses a JOIN videos v ON v.id = a.video_id WHERE v.user_id = $1",
		userID,
	).Scan(&total); err != nil {
		return nil, 0, dto.Error(err)
	}

	rows, err := tx.Query(ctx,
		"SELECT "+analysisSummaryColumns+" FROM pose_analyses a JOIN videos v ON v.id = a.video_id WHERE v.user_id = $1 ORDER BY a.created_at DESC, a.id DESC LIMIT $2 OFFSET $3",
		userID, pagination.Limit, pagination.Offset)
	if err != nil {
		return nil, 0, dto.Error(err)
	}

	dbSummaries, err := pgx.CollectRows(rows, pgx.RowToStructByName[dto.PoseAnalysisSummary])
	if err != nil {
		return nil, 0, dto.Error(err)
	}

	return dto.PoseAnalysisSummariesToPoseAnalysisSummaries(dbSummaries), total, nil
}

// ListVisiblePoseAnalysisSummaries returns one page of the analyses of the owner's videos with one
// of the visibilities, newest first, and their total count.
func (r *PostgresRepository) ListVisiblePoseAnalysisSummaries(ctx context.Context, ownerID uuid.UUID, visibilities []model.Visibility, pagination model.Pagination) ([]model.PoseAnalysisSummary, int, error) {
	tx := r.getTx(ctx)

	const visibleOf = " FROM pose_analyses a JOIN videos v ON v.id = a.video_id WHERE v.user_id = $1 AND a.visibility::text = ANY($2::text[])"
	allowed := make([]string, 0, len(visibilities))
	for _, visibility := range visibilities {
		allowed = append(allowed, string(visibility))
	}

	var total int
	if err := tx.QueryRow(ctx, "SELECT COUNT(*)"+visibleOf, ownerID, allowed).Scan(&total); err != nil {
		return nil, 0, dto.Error(err)
	}

	rows, err := tx.Query(ctx,
		"SELECT "+analysisSummaryColumns+visibleOf+" ORDER BY a.created_at DESC, a.id DESC LIMIT $3 OFFSET $4",
		ownerID, allowed, pagination.Limit, pagination.Offset)
	if err != nil {
		return nil, 0, dto.Error(err)
	}

	dbSummaries, err := pgx.CollectRows(rows, pgx.RowToStructByName[dto.PoseAnalysisSummary])
	if err != nil {
		return nil, 0, dto.Error(err)
	}

	return dto.PoseAnalysisSummariesToPoseAnalysisSummaries(dbSummaries), total, nil
}

func (r *PostgresRepository) UpdatePoseAnalysis(ctx context.Context, partial model.PoseAnalysisPartial) (model.PoseAnalysis, error) {
	tx := r.getTx(ctx)

	setParts := []string{}
	args := []any{}

	setArg(&setParts, &args, "status", partial.Status)
	setArg(&setParts, &args, "visibility", partial.Visibility)
	setArg(&setParts, &args, "progress", partial.Progress)
	setArg(&setParts, &args, "result", partial.Result)
	setArg(&setParts, &args, "error", partial.Error)
	setArg(&setParts, &args, "processing_time_ms", partial.ProcessingTimeMS)
	setArg(&setParts, &args, "started_at", partial.StartedAt)
	setArg(&setParts, &args, "completed_at", partial.CompletedAt)
	setArg(&setParts, &args, "created_at", partial.CreatedAt)
	setArg(&setParts, &args, "updated_at", partial.UpdatedAt)

	if len(setParts) == 0 {
		return model.PoseAnalysis{}, model.ErrNotFound
	}

	args = append(args, partial.ID)

	query := fmt.Sprintf(
		"UPDATE pose_analyses SET %s WHERE id = $%d RETURNING *",
		strings.Join(setParts, ", "),
		len(args),
	)

	rows, err := tx.Query(ctx, query, args...)
	if err != nil {
		return model.PoseAnalysis{}, dto.Error(err)
	}

	dbAnalysis, err := pgx.CollectExactlyOneRow(rows, pgx.RowToStructByName[dto.PoseAnalysis])
	if err != nil {
		return model.PoseAnalysis{}, dto.Error(err)
	}

	return dbAnalysis.ToPoseAnalysis(), nil
}

func (r *PostgresRepository) DeletePoseAnalysis(ctx context.Context, id uuid.UUID) error {
	tx := r.getTx(ctx)

	_, err := tx.Exec(ctx,
		"DELETE FROM pose_analyses WHERE id = $1",
		id)
	if err != nil {
		return dto.Error(err)
	}

	return nil
}
