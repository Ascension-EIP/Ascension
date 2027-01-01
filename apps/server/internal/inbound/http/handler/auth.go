// @date 2026-09-29
// @file auth.go
// @brief File description.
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

type AuthHandler struct {
	s *service.AuthService
}

func NewAuthHandler(s *service.AuthService) AuthHandler {
	return AuthHandler{s: s}
}

// Register creates an account and logs it in (POST /v1/auth/register).
//
//	@Summary	Create an account
//	@Tags	Auth
//	@Accept	json
//	@Produce	json
//	@Param	request body request.RegisterForm true "Body"
//	@Success	201	{object} response.LoginResponse	"Account created and logged in"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Email or username already used, invalid value, or unexpected failure"
//	@Router	/auth/register [post]
func (h *AuthHandler) Register(c *gin.Context) {
	var req request.RegisterForm
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}
	form, err := req.IntoRegisterForm()
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	user, tokens, err := h.s.Register(c.Request.Context(), form, utils.ClientInfo(c), req.Remember)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusCreated, response.TokensUserToResponse(tokens, user))
}

// Login opens a session (POST /v1/auth/login).
//
//	@Summary	Log in with an email or a username
//	@Tags	Auth
//	@Accept	json
//	@Produce	json
//	@Param	request body request.LoginForm true "Body"
//	@Success	201	{object} response.LoginResponse	"Logged in"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown user, wrong password, or unexpected failure"
//	@Router	/auth/login [post]
func (h *AuthHandler) Login(c *gin.Context) {
	var req request.LoginForm
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}
	form, err := req.IntoLoginForm()
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	user, tokens, err := h.s.Login(c.Request.Context(), form, utils.ClientInfo(c), req.Remember)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusCreated, response.TokensUserToResponse(tokens, user))
}

// Logout revokes a refresh token of the user (DELETE /v1/auth/logout).
//
//	@Summary	Log out
//	@Tags	Auth
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	request body request.RefreshToken true "Body"
//	@Success	204	"Refresh token revoked"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/auth/logout [delete]
func (h *AuthHandler) Logout(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.RefreshToken
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	if err := h.s.Logout(c.Request.Context(), user.ID, req.Token); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}

// RefreshToken issues a new access token (PUT /v1/auth/refresh).
//
//	@Summary	Refresh the access token
//	@Tags	Auth
//	@Accept	json
//	@Produce	json
//	@Param	request body request.RefreshToken true "Body"
//	@Success	201	{object} response.AccessTokenResponse	"New access token"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown or expired refresh token, or unexpected failure"
//	@Router	/auth/refresh [put]
func (h *AuthHandler) RefreshToken(c *gin.Context) {
	var req request.RefreshToken
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	accessToken, err := h.s.RefreshAccessToken(c.Request.Context(), req.Token)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusCreated, response.AccessTokenToResponse(accessToken))
}
