// @date 2026-11-15
// @file advice.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package handler

import (
	"net/http"

	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/dto/response"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/macro"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/utils"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/service"
	"github.com/gin-gonic/gin"
)

type AdviceHandler struct {
	s *service.AdviceService
}

func NewAdviceHandler(s *service.AdviceService) AdviceHandler {
	return AdviceHandler{s: s}
}

// Trigger queues the coaching advice of a video (POST /v1/advices/:id).
//
//	@Summary	Ask for the advice of a video
//	@Tags	Advices
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Video ID" format(uuid)
//	@Success	202	{object} response.AdviceResponse	"Advice queued: poll GET /advices/{id}"
//	@Failure	400	{string} string	"Invalid identifier or body, as a plain JSON string"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown video, video still uploading, or unexpected failure"
//	@Router	/advices/{id} [post]
func (h *AdviceHandler) Trigger(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	videoIDStr := c.Param("id")
	videoID, err := uuid.Parse(videoIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, err.Error())
		return
	}

	advice, err := h.s.TriggerAdvice(c.Request.Context(), user.ID, videoID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusAccepted, response.AdviceToResponse(advice))
}

// GetByID returns the advice of a video (GET /v1/advices/:id).
//
//	@Summary	Get the advice of a video
//	@Tags	Advices
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Video ID" format(uuid)
//	@Success	200	{object} response.AdviceResponse	"OK"
//	@Failure	400	{string} string	"Invalid identifier or body, as a plain JSON string"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	404	{object} response.Error	"No advice for this video, or not the user's video"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/advices/{id} [get]
func (h *AdviceHandler) GetByID(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	videoIDStr := c.Param("id")
	videoID, err := uuid.Parse(videoIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, err.Error())
		return
	}

	advice, err := h.s.GetAdviceByVideoID(c.Request.Context(), user.ID, videoID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.AdviceToResponse(advice))
}

// Retry queues a failed advice again (POST /v1/advices/:id/retry).
//
//	@Summary	Retry a failed advice
//	@Tags	Advices
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Video ID" format(uuid)
//	@Success	202	{object} response.AdviceResponse	"Advice queued again"
//	@Failure	400	{string} string	"Invalid identifier or body, as a plain JSON string"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	404	{object} response.Error	"No failed advice for this video, or not the user's video"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/advices/{id}/retry [post]
func (h *AdviceHandler) Retry(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	videoIDStr := c.Param("id")
	videoID, err := uuid.Parse(videoIDStr)
	if err != nil {
		c.JSON(http.StatusBadRequest, err.Error())
		return
	}

	advice, err := h.s.RetryAdvice(c.Request.Context(), user.ID, videoID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusAccepted, response.AdviceToResponse(advice))
}
