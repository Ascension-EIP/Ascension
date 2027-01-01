// @date 2027-01-01
// @file public_profile_integration_test.go
// @brief Endpoint tests of the friend removal and the public profile against PostgreSQL.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2027 Ascension
// @status done
package router

import (
	"testing"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/testutil/pgtest"
)

func TestAnalysisAccessWithPostgres(t *testing.T) {
	db := pgtest.Open(t)
	testAnalysisAccess(t, socialFixture{
		repo:       db.Repo,
		createUser: db.CreateUserNamed,
		block:      db.BlockPair,
	})
}

func TestAdviceAccessWithPostgres(t *testing.T) {
	db := pgtest.Open(t)
	testAdviceAccess(t, db.Repo, db.CreateUser(t), db.CreateUser(t))
}

func TestPublicProfileWithPostgres(t *testing.T) {
	db := pgtest.Open(t)
	testPublicProfile(t, socialFixture{
		repo:       db.Repo,
		createUser: db.CreateUserNamed,
		deactivate: db.DeactivateUser,
		block:      db.BlockPair,
	})
}
