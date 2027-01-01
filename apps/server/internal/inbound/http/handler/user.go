// @date 2026-09-12
// @file user.go
// @brief File description.
// @project Ascension
// @author DimitriLaPoudre <lou.pellegrino@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package handler

import (
	"net/http"
	"uuid"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/dto/request"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/dto/response"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/inbound/http/utils"
	"github.com/Ascension-EIP/Ascension/apps/server/internal/service"
	"github.com/gin-gonic/gin"
)

type UserHandler struct {
	s *service.UserService
}

func NewUserHandler(s *service.UserService) UserHandler {
	return UserHandler{s: s}
}

// Create creates a user (POST /v1/users).
//
//	@Summary	Create a user (admin)
//	@Tags	Users
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	request body request.CreateUser true "Body"
//	@Success	201	{object} response.User	"User created"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token, or not an admin"
//	@Failure	500	{object} response.Error	"Email or username already used, invalid value, or unexpected failure"
//	@Router	/users [post]
func (h *UserHandler) Create(c *gin.Context) {
	var req request.CreateUser
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}
	user, err := req.IntoUser()
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	createdUser, err := h.s.CreateUser(c.Request.Context(), user)
	if err != nil {
		utils.Error(c, err)
		return
	}

	resp := response.UserToResponse(createdUser)
	c.JSON(http.StatusCreated, resp)
}

// GetByID returns a user (GET /v1/users/:id).
//
//	@Summary	Get a user (admin)
//	@Tags	Users
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "User ID" format(uuid)
//	@Success	200	{object} response.User	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token, or not an admin"
//	@Failure	500	{object} response.Error	"Unknown user, or unexpected failure"
//	@Router	/users/{id} [get]
func (h *UserHandler) GetByID(c *gin.Context) {
	id := c.Param("id")
	userID, err := uuid.Parse(id)
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	user, err := h.s.GetUserByID(c.Request.Context(), userID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	resp := response.UserToResponse(user)
	c.JSON(http.StatusOK, resp)
}

// List returns every user (GET /v1/users).
//
//	@Summary	List the users (admin)
//	@Tags	Users
//	@Produce	json
//	@Security	Bearer
//	@Success	200	{array} response.User	"OK"
//	@Failure	401	"Missing or invalid access token, or not an admin"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/users [get]
func (h *UserHandler) List(c *gin.Context) {
	users, err := h.s.ListAllUsers(c.Request.Context())
	if err != nil {
		utils.Error(c, err)
		return
	}

	resp := response.UsersToResponse(users)
	c.JSON(http.StatusOK, resp)
}

// Update changes the given fields of a user (PUT /v1/users/:id).
//
//	@Summary	Update a user (admin)
//	@Tags	Users
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "User ID" format(uuid)
//	@Param	request body request.UpdateUser true "Body"
//	@Success	200	{object} response.User	"User updated"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token, or not an admin"
//	@Failure	500	{object} response.Error	"Unknown user, missing or invalid field, or unexpected failure"
//	@Router	/users/{id} [put]
func (h *UserHandler) Update(c *gin.Context) {
	var req request.UpdateUser
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}
	id := c.Param("id")
	user, err := req.IntoUserPartial(id)
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	updatedUser, err := h.s.UpdateUser(c.Request.Context(), user)
	if err != nil {
		utils.Error(c, err)
		return
	}

	resp := response.UserToResponse(updatedUser)
	c.JSON(http.StatusOK, resp)
}

// Delete deletes a user (DELETE /v1/users/:id).
//
//	@Summary	Delete a user (admin)
//	@Tags	Users
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "User ID" format(uuid)
//	@Success	204	"User deleted"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token, or not an admin"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/users/{id} [delete]
func (h *UserHandler) Delete(c *gin.Context) {
	id := c.Param("id")
	userID, err := uuid.Parse(id)
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	if err := h.s.DeleteUser(c.Request.Context(), userID); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}
