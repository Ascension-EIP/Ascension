// @date 2026-09-24
// @file video.go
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

type VideoHandler struct {
	s *service.VideoService
}

func NewVideoHandler(s *service.VideoService) VideoHandler {
	return VideoHandler{s: s}
}

// GetDownloadURL presigns the download of a video (GET /v1/videos/download-url/:id).
//
//	@Summary	Get a presigned download URL
//	@Tags	Videos
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Video ID" format(uuid)
//	@Success	200	{object} response.DownloadURL	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown video, video still uploading, or unexpected failure"
//	@Router	/videos/download-url/{id} [get]
func (h *VideoHandler) GetDownloadURL(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	id := c.Param("id")
	videoID, err := uuid.Parse(id)
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	url, err := h.s.GetDownloadURL(c.Request.Context(), videoID, user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.DownloadURLToResponse(url))
}

// GetUploadURL creates a video and presigns its upload (POST /v1/videos/upload-url).
//
//	@Summary	Get a presigned upload URL
//	@Tags	Videos
//	@Accept	json
//	@Produce	json
//	@Security	Bearer
//	@Param	request body request.VideoUpload true "Body"
//	@Success	200	{object} response.UploadURL	"Upload the file to the URL with PUT"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	422	{object} response.Error	"Not a climbing session of the user"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Invalid value, or unexpected failure"
//	@Router	/videos/upload-url [post]
func (h *VideoHandler) GetUploadURL(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var req request.VideoUpload
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}
	videoMetadata, videoConfig, err := req.IntoVideoMetadataAndVideoConfig()
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	url, err := h.s.GetUploadURL(c.Request.Context(), user.ID, videoMetadata, videoConfig)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.UploadURLToResponse(url))
}

// UploadComplete confirms the file is in the storage (PUT /v1/videos/upload-done/:id).
//
//	@Summary	Confirm an upload
//	@Tags	Videos
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Video ID" format(uuid)
//	@Success	204	"Upload confirmed"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown video, file not uploaded yet, or unexpected failure"
//	@Router	/videos/upload-done/{id} [put]
func (h *VideoHandler) UploadComplete(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	id := c.Param("id")
	videoID, err := uuid.Parse(id)
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	if err := h.s.UploadComplete(c.Request.Context(), videoID, user.ID); err != nil {
		utils.Error(c, err)
		return
	}

	c.Status(http.StatusNoContent)
}

// GetVideo returns a video of the user (GET /v1/videos/:id).
//
//	@Summary	Get one of my videos
//	@Tags	Videos
//	@Produce	json
//	@Security	Bearer
//	@Param	id path string true "Video ID" format(uuid)
//	@Success	200	{object} response.Video	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unknown video, or unexpected failure"
//	@Router	/videos/{id} [get]
func (h *VideoHandler) GetVideo(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	id := c.Param("id")
	videoID, err := uuid.Parse(id)
	if err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	video, err := h.s.GetVideoByUserID(c.Request.Context(), videoID, user.ID)
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.VideoToResponse(video))
}

// ListVideos returns one page of the videos of the user (GET /v1/videos?limit=&offset=).
//
//	@Summary	List my videos
//	@Tags	Videos
//	@Produce	json
//	@Security	Bearer
//	@Param	limit query int false "Page size" minimum(1) maximum(20) default(10)
//	@Param	offset query int false "Items to skip" minimum(0) default(0)
//	@Success	200	{array} response.Video	"OK"
//	@Failure	400	{object} response.Error	"Invalid identifier, query or body"
//	@Failure	401	"Missing or invalid access token"
//	@Failure	429	"Too many requests"
//	@Failure	500	{object} response.Error	"Unexpected failure"
//	@Router	/videos [get]
func (h *VideoHandler) ListVideos(c *gin.Context) {
	user, err := utils.GetFromContext[model.User](c, macro.Me)
	if err != nil {
		c.Status(http.StatusInternalServerError)
		return
	}

	var query request.PaginationQuery
	if err := c.ShouldBindQuery(&query); err != nil {
		c.JSON(http.StatusBadRequest, response.NewError(err))
		return
	}

	videos, err := h.s.ListVideosByUserID(c.Request.Context(), user.ID, query.IntoPagination())
	if err != nil {
		utils.Error(c, err)
		return
	}

	c.JSON(http.StatusOK, response.VideosToResponse(videos))
}
