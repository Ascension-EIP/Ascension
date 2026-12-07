// @date 2026-11-13
// @file analysis.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package handler

import (
	"net/http"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/dto/request"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/dto/response"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/macro"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/utils"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/service"
	"github.com/gin-gonic/gin"
)

type AnalysisHandler struct {
	s *service.AnalysisService
}

func NewAnalysisHandler(s *service.AnalysisService) AnalysisHandler {
	return AnalysisHandler{s: s}
}

func (h *AnalysisHandler) Create(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.CreateAnalyseRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, err.Error())
		return
	}
	analysisConfig := req.IntoAnalysisConfig()

	analysis, err := h.s.TriggerAnalysis(c.Request.Context(), user.ID, analysisConfig)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusAccepted, response.AnalysisToResponse(analysis))
}

// List returns one page of the user's analyses, newest first (GET /v1/analysis?limit=&offset=).
func (h *AnalysisHandler) List(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.PageQuery
	if err := c.ShouldBindQuery(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	pagination, err := req.IntoPagination()
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	page, err := h.s.ListAnalyses(c.Request.Context(), user.ID, pagination)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.AnalysisSummaryPageToResponse(page))
}

func (h *AnalysisHandler) GetByID(c *gin.Context) {
	idStr := c.Param("id")
	id, err := uuid.Parse(idStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, err.Error())
		return
	}

	analysis, err := h.s.GetAnalysisByID(c.Request.Context(), id)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.AnalysisToResponse(analysis))
}

func (h *AnalysisHandler) Delete(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	if err := h.s.DeleteAnalysis(c.Request.Context(), id, user.ID); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}

// Events streams the analysis status as Server-Sent Events (GET /v1/analysis/:id/events).
// It verifies the user owns the analysis before opening the stream, sends the current
// status, then forwards every status event published by the AI worker until the job
// reaches a terminal state or the client disconnects.
func (h *AnalysisHandler) Events(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	id, err := uuid.Parse(c.Param("id"))
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	ctx := c.Request.Context()

	analysis, err := h.s.GetAnalysisByUser(ctx, id, user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	updates, unsubscribe, err := h.s.SubscribeAnalysisStatus(ctx, id, user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}
	defer unsubscribe()

	c.Header("Content-Type", "text/event-stream")
	c.Header("Cache-Control", "no-cache")
	c.Header("Connection", "keep-alive")
	c.Header("Access-Control-Allow-Origin", "*")
	c.Status(http.StatusOK)

	sendStatus := func(status model.JobStatus, message *string) {
		c.SSEvent("pose_analysis_status", gin.H{"status": status, "message": message})
		c.Writer.Flush()
	}
	isTerminal := func(status model.JobStatus) bool {
		return status == model.JobStatusSuccess || status == model.JobStatusFailed
	}

	sendStatus(analysis.Status, analysis.Error)
	if isTerminal(analysis.Status) {
		return
	}

	for {
		select {
		case <-ctx.Done():
			return

		case status, ok := <-updates:
			if !ok {
				return
			}
			jobStatus, err := service.JobStatusFromWorker(status.Status)
			if err != nil {
				continue
			}
			sendStatus(jobStatus, status.Message)
			if isTerminal(jobStatus) {
				return
			}
		}
	}
}
