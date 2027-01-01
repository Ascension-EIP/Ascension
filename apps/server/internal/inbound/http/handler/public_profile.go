// @date 2027-01-01
// @file public_profile.go
// @brief HTTP handler of /v1/users/:id/profile.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2027 Ascension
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

// PublicProfileHandler serves the page of a user to the others.
type PublicProfileHandler struct {
	s *service.PublicProfileService
}

// NewPublicProfileHandler builds a PublicProfileHandler.
func NewPublicProfileHandler(s *service.PublicProfileService) PublicProfileHandler {
	return PublicProfileHandler{s: s}
}

// Get returns a user with one page of the analyses the caller may see
// (GET /v1/users/:id/profile?limit=&offset=).
//
//	@Summary	Get the page of a user
//	@Tags	Community
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "User ID" format(uuid)
//	@Param	limit query int false "Page size" minimum(1) maximum(100) default(20)
//	@Param	offset query int false "Items to skip" minimum(0) default(0)
//	@Success	200	{object} response.PublicProfile	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown user"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/users/{id}/profile [get]
func (h *PublicProfileHandler) Get(c *gin.Context) {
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

	profile, err := h.s.GetPublicProfile(c.Request.Context(), user.ID, id, pagination)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.PublicProfileToResponse(profile))
}
