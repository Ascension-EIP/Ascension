// @date 2026-11-13
// @file friendship.go
// @brief HTTP handlers of /v1/friends and /v1/users/search.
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

// FriendshipHandler serves the authenticated user's friendships and the user search.
type FriendshipHandler struct {
	s *service.FriendshipService
}

// NewFriendshipHandler builds a FriendshipHandler.
func NewFriendshipHandler(s *service.FriendshipService) FriendshipHandler {
	return FriendshipHandler{s: s}
}

// SendRequest sends a friend request to a user (POST /v1/friends/requests/:userId).
//
//	@Summary	Send a friend request
//	@Tags	Community
//	@Produce	json
//	@Security	Bearer
//	@Param	userId path string true "User to ask" format(uuid)
//	@Success	201	{object} response.Friendship	"Request sent"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown user"
//	@Failure	409	{object} response.Error	"Already friends, or request already pending"
//	@Failure	422	{object} response.Error	"Request to yourself"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/friends/requests/{userId} [post]
func (h *FriendshipHandler) SendRequest(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	addresseeID, err := uuid.Parse(c.Param("userId"))
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	friendship, err := h.s.SendFriendRequest(c.Request.Context(), user.ID, addresseeID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusCreated, response.FriendshipToResponse(friendship))
}

// ListRequests returns the pending requests received and sent (GET /v1/friends/requests).
//
//	@Summary	List my pending friend requests
//	@Tags	Community
//	@Produce	json
//	@Security	Bearer
//	@Success	200	{object} response.FriendRequests	"OK"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/friends/requests [get]
func (h *FriendshipHandler) ListRequests(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	requests, err := h.s.ListFriendRequests(c.Request.Context(), user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.FriendRequestsToResponse(requests))
}

// AnswerRequest accepts (200 with the friendship) or declines (204) a request addressed to
// the user (PUT /v1/friends/requests/:id).
//
//	@Summary	Accept or decline a friend request
//	@Tags	Community
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Request ID" format(uuid)
//	@Param	request body request.AnswerFriendRequest true "Body"
//	@Success	200	{object} response.Friendship	"Request accepted"
//	@Success	204	"Request declined"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Unknown request"
//	@Failure	422	{object} response.Error	"Unknown action"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/friends/requests/{id} [put]
func (h *FriendshipHandler) AnswerRequest(c *gin.Context) {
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

	var req request.AnswerFriendRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	answer := req.IntoFriendRequestAnswer()
	if err := answer.Validate(); err != nil {
		utils.Error(c, err)
		return
	}

	if answer == model.FriendRequestDecline {
		if err := h.s.DeclineFriendRequest(c.Request.Context(), id, user.ID); err != nil {
			utils.Error(c, err)
			return
		}
		c.Status(http.StatusNoContent)
		return
	}

	friendship, err := h.s.AcceptFriendRequest(c.Request.Context(), id, user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.FriendshipToResponse(friendship))
}

// ListFriends returns one page of the user's friends (GET /v1/friends?limit=&offset=).
//
//	@Summary	List my friends
//	@Tags	Community
//	@Produce	json
//	@Security	Bearer
//	@Param	limit query int false "Page size" minimum(1) maximum(100) default(20)
//	@Param	offset query int false "Items to skip" minimum(0) default(0)
//	@Success	200	{object} response.FriendList	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/friends [get]
func (h *FriendshipHandler) ListFriends(c *gin.Context) {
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

	page, err := h.s.ListFriends(c.Request.Context(), user.ID, pagination)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.FriendPageToResponse(page))
}

// RemoveFriend ends the friendship with a user (DELETE /v1/friends/:userId).
//
//	@Summary	Remove a friend
//	@Tags	Community
//	@Produce	json
//	@Security	Bearer
//	@Param	userId path string true "Friend to remove" format(uuid)
//	@Success	204	"Friend removed"
//	@Failure	400	{object} response.Error	"Invalid identifier, or yourself"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	404	{object} response.Error	"Not a friend"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/friends/{userId} [delete]
func (h *FriendshipHandler) RemoveFriend(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	friendID, err := uuid.Parse(c.Param("userId"))
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	if friendID == user.ID {
		c.JSON(http.StatusBadRequest, response.Error{Message: "cannot remove yourself from your friends"})
		return
	}

	if err := h.s.RemoveFriend(c.Request.Context(), user.ID, friendID); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}

// SearchUsers finds users by username (GET /v1/users/search?q=&limit=&offset=).
//
//	@Summary	Search users by username
//	@Tags	Community
//	@Produce	json
//	@Security	Bearer
//	@Param	q query string true "Part of a username" minlength(2) maxlength(30)
//	@Param	limit query int false "Page size" minimum(1) maximum(100) default(20)
//	@Param	offset query int false "Items to skip" minimum(0) default(0)
//	@Success	200	{object} response.UserSearchList	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	422	{object} response.Error	"Invalid search"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/users/search [get]
func (h *FriendshipHandler) SearchUsers(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.UserSearchQuery
	if err := c.ShouldBindQuery(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	pagination, err := req.IntoPagination()
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	page, err := h.s.SearchUsers(c.Request.Context(), user.ID, req.Q, pagination)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.UserSearchPageToResponse(page))
}
