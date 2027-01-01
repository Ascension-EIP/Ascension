// @date 2026-11-13
// @file user_body_constraint.go
// @brief HTTP handlers of /v1/profile/constraints.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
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

// UserBodyConstraintHandler serves the authenticated user's body constraints.
type UserBodyConstraintHandler struct {
	s *service.UserBodyConstraintService
}

// NewUserBodyConstraintHandler builds a UserBodyConstraintHandler.
func NewUserBodyConstraintHandler(s *service.UserBodyConstraintService) UserBodyConstraintHandler {
	return UserBodyConstraintHandler{s: s}
}

// List returns the user's active constraints (GET /v1/profile/constraints).
//
//	@Summary	List my active body constraints
//	@Tags	Profile
//	@Produce	json
//	@Security	Bearer
//	@Success	200	{object} response.UserBodyConstraintList	"OK"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/profile/constraints [get]
func (h *UserBodyConstraintHandler) List(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	constraints, err := h.s.ListActiveConstraints(c.Request.Context(), user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.UserBodyConstraintsToResponse(constraints))
}

// Declare records a constraint on a zone (POST /v1/profile/constraints): 201 Created for a
// new active constraint, 200 OK when it replaces the one already active on the zone.
//
//	@Summary	Declare an injured or missing zone
//	@Tags	Profile
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	request body request.DeclareUserBodyConstraint true "Body"
//	@Success	200	{object} response.UserBodyConstraint	"Active constraint of the zone replaced"
//	@Success	201	{object} response.UserBodyConstraint	"Constraint created"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	422	{object} response.Error	"Invalid value"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/profile/constraints [post]
func (h *UserBodyConstraintHandler) Declare(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.DeclareUserBodyConstraint
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	constraint, created, err := h.s.DeclareConstraint(c.Request.Context(), user.ID, req.IntoUserBodyConstraintConfig())
	if err != nil {
		utils.Error(c, err)
		return
	}

	status := http.StatusOK
	if created {
		status = http.StatusCreated
	}
	c.JSON(status, response.UserBodyConstraintToResponse(constraint))
}

// Remove resolves an injury or deletes a missing zone (DELETE /v1/profile/constraints/:id).
//
//	@Summary	Remove a body constraint
//	@Tags	Profile
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Constraint ID" format(uuid)
//	@Success	204	"Constraint resolved or deleted"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown constraint"
//	@Failure	422	{object} response.Error	"The injury starts after today"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/profile/constraints/{id} [delete]
func (h *UserBodyConstraintHandler) Remove(c *gin.Context) {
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

	if err := h.s.RemoveConstraint(c.Request.Context(), id, user.ID); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}
