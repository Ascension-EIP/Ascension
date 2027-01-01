// @date 2026-11-13
// @file pose_analysis.go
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

type PoseAnalysisHandler struct {
	s *service.PoseAnalysisService
}

func NewPoseAnalysisHandler(s *service.PoseAnalysisService) PoseAnalysisHandler {
	return PoseAnalysisHandler{s: s}
}

// Create queues the analysis of a video (POST /v1/analysis).
//
//	@Summary	Analyse a video
//	@Tags	Analysis
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	request body request.CreatePoseAnalysisRequest true "Body"
//	@Success	202	{object} response.PoseAnalysisResponse	"Analysis queued: poll GET /analysis/{id}"
//	@Failure	400	{string} string	"Invalid identifier or body, as a plain JSON string"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown video, video still uploading, invalid value, or unexpected failure"
//	@Router	/analysis [post]
func (h *PoseAnalysisHandler) Create(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.CreatePoseAnalysisRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, err.Error())
		return
	}
	analysisConfig := req.IntoPoseAnalysisConfig()

	analysis, err := h.s.TriggerPoseAnalysis(c.Request.Context(), user.ID, analysisConfig)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusAccepted, response.PoseAnalysisToResponse(analysis))
}

// List returns one page of the user's analyses, newest first (GET /v1/analysis?limit=&offset=).
//
//	@Summary	List my analyses
//	@Tags	Analysis
//	@Produce	json
//	@Security	Bearer
//	@Param	limit query int false "Page size" minimum(1) maximum(100) default(20)
//	@Param	offset query int false "Items to skip" minimum(0) default(0)
//	@Success	200	{object} response.PoseAnalysisSummaryList	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/analysis [get]
func (h *PoseAnalysisHandler) List(c *gin.Context) {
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

	page, err := h.s.ListPoseAnalyses(c.Request.Context(), user.ID, pagination)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.PoseAnalysisSummaryPageToResponse(page))
}

// GetByID returns an analysis the user may see, with its progress and result (GET /v1/analysis/:id).
//
//	@Summary	Get an analysis
//	@Tags	Analysis
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Analysis ID" format(uuid)
//	@Success	200	{object} response.PoseAnalysisResponse	"OK"
//	@Failure	400	{string} string	"Invalid identifier or body, as a plain JSON string"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	404	{object} response.Error	"Unknown analysis, or not visible to the user"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/analysis/{id} [get]
func (h *PoseAnalysisHandler) GetByID(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	idStr := c.Param("id")
	id, err := uuid.Parse(idStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, err.Error())
		return
	}

	analysis, err := h.s.GetPoseAnalysisByID(c.Request.Context(), user.ID, id)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.PoseAnalysisToResponse(analysis))
}

// Delete deletes an analysis of the user (DELETE /v1/analysis/:id).
//
//	@Summary	Delete an analysis
//	@Tags	Analysis
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Analysis ID" format(uuid)
//	@Success	204	"Analysis deleted"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown analysis, or one of another user"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/analysis/{id} [delete]
func (h *PoseAnalysisHandler) Delete(c *gin.Context) {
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

	if err := h.s.DeletePoseAnalysis(c.Request.Context(), id, user.ID); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}
