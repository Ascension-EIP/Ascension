// @date 2026-09-24
// @file user_profile.go
// @brief HTTP handlers for the authenticated user's profile (GET/PUT /profile).
// @project Ascension
// @author DimitriLaPoudre <lou.pellegrino@epitech.eu>, Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package handler

import (
	"net/http"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/dto/request"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/dto/response"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/macro"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/utils"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/model"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/service"
	"github.com/gin-gonic/gin"
)

type ProfileHandler struct {
	s *service.UserProfileService
}

func NewUserProfileHandler(s *service.UserProfileService) ProfileHandler {
	return ProfileHandler{s: s}
}

// GetMyProfile returns the profile of the user (GET /v1/profile).
//
//	@Summary	Get my profile
//	@Tags	Profile
//	@Produce	json
//	@Security	Bearer
//	@Success	200	{object} response.UserProfile	"OK"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"No profile, or unexpected failure"
//	@Router	/profile [get]
func (h *ProfileHandler) GetMyProfile(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	userProfile, err := h.s.GetUserProfileByUserID(c.Request.Context(), user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.UserProfileToResponse(userProfile))
}

// UpdateMyProfile changes the given fields of the profile (PUT /v1/profile).
//
//	@Summary	Update my profile
//	@Tags	Profile
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	request body request.UpdateUserProfile true "Body"
//	@Success	200	{object} response.UserProfile	"Profile updated"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	422	{object} response.Error	"Invalid value"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown enum value, nothing to change, or unexpected failure"
//	@Router	/profile [put]
func (h *ProfileHandler) UpdateMyProfile(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.UpdateUserProfile
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	userProfile, err := h.s.UpdateUserProfile(c.Request.Context(), req.IntoPartial(user.ID))
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.UserProfileToResponse(userProfile))
}
