// @date 2026-11-12
// @file climbing_session.go
// @brief HTTP handlers of the climbing session lifecycle (/v1/sessions).
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package handler

import (
	"errors"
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

// ClimbingSessionHandler serves the authenticated user's climbing sessions.
type ClimbingSessionHandler struct {
	s *service.ClimbingSessionService
}

// NewClimbingSessionHandler builds a ClimbingSessionHandler.
func NewClimbingSessionHandler(s *service.ClimbingSessionService) ClimbingSessionHandler {
	return ClimbingSessionHandler{s: s}
}

// Create starts a climbing session (POST /v1/sessions).
//
//	@Summary	Start a climbing session
//	@Tags	Sessions
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	request body request.StartClimbingSession false "Body"
//	@Success	201	{object} response.ClimbingSession	"Session started"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	422	{object} response.Error	"Invalid value"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/sessions [post]
func (h *ClimbingSessionHandler) Create(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.StartClimbingSession
	if c.Request.ContentLength != 0 {
		if err := c.ShouldBindJSON(&req); err != nil {
			c.JSON(http.StatusBadRequest, response.NewError(err))
			return
		}
	}

	session, err := h.s.StartClimbingSession(c.Request.Context(), user.ID, req.IntoClimbingSessionConfig())
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusCreated, response.ClimbingSessionToResponse(session))
}

// List returns one page of the user's climbing sessions (GET /v1/sessions?limit=&offset=).
//
//	@Summary	List my climbing sessions
//	@Tags	Sessions
//	@Produce	json
//	@Security	Bearer
//	@Param	limit query int false "Page size" minimum(1) maximum(100) default(20)
//	@Param	offset query int false "Items to skip" minimum(0) default(0)
//	@Success	200	{object} response.ClimbingSessionList	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/sessions [get]
func (h *ClimbingSessionHandler) List(c *gin.Context) {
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

	page, err := h.s.ListClimbingSessions(c.Request.Context(), user.ID, pagination)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.ClimbingSessionPageToResponse(page))
}

// GetByID returns a climbing session with its analyses (GET /v1/sessions/:id).
//
//	@Summary	Get a climbing session with its analyses
//	@Tags	Sessions
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Session ID" format(uuid)
//	@Success	200	{object} response.ClimbingSessionDetails	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown session"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/sessions/{id} [get]
func (h *ClimbingSessionHandler) GetByID(c *gin.Context) {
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

	details, err := h.s.GetClimbingSessionDetails(c.Request.Context(), id, user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.ClimbingSessionDetailsToResponse(details))
}

// GetActive returns the user's ongoing climbing session with its analyses, or 204 No Content
// when every session has ended (GET /v1/sessions/active).
//
//	@Summary	Get my ongoing climbing session
//	@Tags	Sessions
//	@Produce	json
//	@Security	Bearer
//	@Success	200	{object} response.ClimbingSessionDetails	"OK"
//	@Success	204	"No ongoing session"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/sessions/active [get]
func (h *ClimbingSessionHandler) GetActive(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	details, err := h.s.GetActiveClimbingSession(c.Request.Context(), user.ID)
	if errors.Is(err, model.ErrClimbingSessionNotFound) {
		c.Status(http.StatusNoContent)
		return
	}
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.ClimbingSessionDetailsToResponse(details))
}

// AddAnalysis links one of the user's analyses to a climbing session (POST /v1/sessions/:id/analyses).
//
//	@Summary	Link an analysis to a climbing session
//	@Tags	Sessions
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Session ID" format(uuid)
//	@Param	request body request.AddPoseAnalysisToClimbingSession true "Body"
//	@Success	204	"Analysis linked"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown session or analysis"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/sessions/{id}/analyses [post]
func (h *ClimbingSessionHandler) AddAnalysis(c *gin.Context) {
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

	var req request.AddPoseAnalysisToClimbingSession
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	if err := h.s.AddPoseAnalysisToClimbingSession(c.Request.Context(), id, *req.PoseAnalysisID, user.ID); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}

// Update changes the title, the notes or the end time of a climbing session (PUT /v1/sessions/:id).
//
//	@Summary	Update or end a climbing session
//	@Tags	Sessions
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Session ID" format(uuid)
//	@Param	request body request.UpdateClimbingSession true "Body"
//	@Success	200	{object} response.ClimbingSession	"Session updated"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown session"
//	@Failure	422	{object} response.Error	"Invalid value"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/sessions/{id} [put]
func (h *ClimbingSessionHandler) Update(c *gin.Context) {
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

	var req request.UpdateClimbingSession
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	session, err := h.s.UpdateClimbingSession(c.Request.Context(), req.IntoPartial(id, user.ID), req.IntoParticipantIDs())
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.ClimbingSessionToResponse(session))
}

// Delete deletes a climbing session (DELETE /v1/sessions/:id?delete_analyses=true).
//
//	@Summary	Delete a climbing session
//	@Tags	Sessions
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Session ID" format(uuid)
//	@Param	delete_analyses query bool false "Delete its analyses too" default(false)
//	@Success	204	"Session deleted"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown session"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/sessions/{id} [delete]
func (h *ClimbingSessionHandler) Delete(c *gin.Context) {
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

	var deleteErr error
	if c.Query("delete_analyses") == "true" {
		deleteErr = h.s.DeleteClimbingSessionWithAnalyses(c.Request.Context(), id, user.ID)
	} else {
		deleteErr = h.s.DeleteClimbingSession(c.Request.Context(), id, user.ID)
	}
	if deleteErr != nil {
		utils.Error(c, deleteErr)
		return
	}

	c.Status(http.StatusNoContent)
}
