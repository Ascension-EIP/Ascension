// @date 2026-11-13
// @file error.go
// @brief File description.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>, DimitriLaPoudre <lou.pellegrino@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package model

import "errors"

// var (
// 	ErrUserNotFound    = errors.New("user not found")
// 	ErrInvalidUsername = errors.New("invalid username")
// 	ErrInvalidPassword = errors.New("invalid password")
// 	ErrUsernameExists  = errors.New("username already exists")
// 	ErrInvalidUserType = errors.New("invalid user type")
// 	ErrUnauthorized    = errors.New("unauthorized")
// 	ErrForbidden       = errors.New("forbidden")
// 	ErrInvalidInput    = errors.New("invalid input")
// 	ErrTokenInvalid    = errors.New("token invalid")
// )

var (
	ErrEmailDuplicated = errors.New("email already exists")
	ErrUserNotFound    = errors.New("user not found")
	ErrBadPassword     = errors.New("incorrect password")

	ErrInvalidToken = errors.New("invalid token")

	ErrInvalidInput = errors.New("invalid input")
	ErrConflict     = errors.New("conflict")
	ErrNotFound     = errors.New("not found")
	ErrInternalDB   = errors.New("internal database error")

	// -- Video -- //
	ErrVideoUploading = errors.New("video is uploading")
	ErrVideoNotFound  = errors.New("video not found")

	// -- Climbing session -- //
	ErrClimbingSessionNotFound = errors.New("climbing session not found")

	// -- PoseAnalysis -- //
	ErrAnalysisNotFound = errors.New("analysis not found")
	ErrAdviceNotFound   = errors.New("advice not found")

	// -- User body constraint -- //
	ErrUserBodyConstraintNotFound = errors.New("body constraint not found")

	// -- Friendship -- //
	ErrFriendRequestNotFound = errors.New("friend request not found")
	ErrFriendshipExists      = errors.New("friendship already exists")
	ErrFriendNotFound        = errors.New("friend not found")

	ErrUnknown = errors.New("unknown error")
)
