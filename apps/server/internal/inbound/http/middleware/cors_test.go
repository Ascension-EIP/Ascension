// @date 2026-12-04
// @file cors_test.go
// @brief Unit tests of the CORS middleware.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
package middleware

import (
	"net/http"
	"testing"

	"github.com/gin-gonic/gin"
)

func corsEngine(origins []string) *gin.Engine {
	gin.SetMode(gin.TestMode)
	engine := gin.New()
	engine.Use(CORS(origins))
	engine.GET("/ping", func(c *gin.Context) {
		c.Status(http.StatusOK)
	})
	return engine
}

func TestCORSWildcardPreflightAndRequest(t *testing.T) {
	engine := corsEngine([]string{"*"})

	preflight := serve(engine, http.MethodOptions, "/ping", "", map[string]string{
		"Origin":                         "http://localhost:35513",
		"Access-Control-Request-Method":  "POST",
		"Access-Control-Request-Headers": "content-type,authorization",
	})
	if preflight.Code != http.StatusNoContent {
		t.Fatalf("OPTIONS status = %d, want %d", preflight.Code, http.StatusNoContent)
	}
	if got := preflight.Header().Get("Access-Control-Allow-Origin"); got != "*" {
		t.Errorf("Access-Control-Allow-Origin = %q, want %q", got, "*")
	}
	if got := preflight.Header().Get("Access-Control-Allow-Methods"); got == "" {
		t.Error("expected Access-Control-Allow-Methods to be set")
	}
	if got := preflight.Header().Get("Access-Control-Allow-Headers"); got == "" {
		t.Error("expected Access-Control-Allow-Headers to be set")
	}
	if got := preflight.Header().Get("Access-Control-Allow-Credentials"); got != "" {
		t.Errorf("Access-Control-Allow-Credentials = %q, want empty with wildcard", got)
	}

	res := serve(engine, http.MethodGet, "/ping", "", map[string]string{
		"Origin": "http://localhost:35513",
	})
	if res.Code != http.StatusOK {
		t.Fatalf("GET status = %d, want %d", res.Code, http.StatusOK)
	}
	if got := res.Header().Get("Access-Control-Allow-Origin"); got != "*" {
		t.Errorf("Access-Control-Allow-Origin = %q, want %q", got, "*")
	}
	if got := res.Header().Get("Access-Control-Expose-Headers"); got != "X-Request-ID" {
		t.Errorf("Access-Control-Expose-Headers = %q, want %q", got, "X-Request-ID")
	}
}

func TestCORSAllowedOriginsList(t *testing.T) {
	engine := corsEngine([]string{"https://admin.ascension-eip.fr", " http://localhost:3000 "})

	allowed := serve(engine, http.MethodGet, "/ping", "", map[string]string{
		"Origin": "http://localhost:3000",
	})
	if allowed.Code != http.StatusOK {
		t.Fatalf("GET status = %d, want %d", allowed.Code, http.StatusOK)
	}
	if got := allowed.Header().Get("Access-Control-Allow-Origin"); got != "http://localhost:3000" {
		t.Errorf("Access-Control-Allow-Origin = %q, want %q", got, "http://localhost:3000")
	}
	if got := allowed.Header().Get("Access-Control-Allow-Credentials"); got != "true" {
		t.Errorf("Access-Control-Allow-Credentials = %q, want %q", got, "true")
	}
	if got := allowed.Header().Get("Vary"); got != "Origin" {
		t.Errorf("Vary = %q, want %q", got, "Origin")
	}

	disallowedPreflight := serve(engine, http.MethodOptions, "/ping", "", map[string]string{
		"Origin": "https://evil.example.com",
	})
	if disallowedPreflight.Code != http.StatusForbidden {
		t.Fatalf("disallowed OPTIONS status = %d, want %d", disallowedPreflight.Code, http.StatusForbidden)
	}
	if got := disallowedPreflight.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Errorf("Access-Control-Allow-Origin = %q, want empty", got)
	}

	disallowedGet := serve(engine, http.MethodGet, "/ping", "", map[string]string{
		"Origin": "https://evil.example.com",
	})
	if got := disallowedGet.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Errorf("Access-Control-Allow-Origin = %q, want empty", got)
	}
}

func TestCORSWithoutOriginHeader(t *testing.T) {
	engine := corsEngine([]string{"*"})

	res := serve(engine, http.MethodGet, "/ping", "", nil)
	if res.Code != http.StatusOK {
		t.Fatalf("GET status = %d, want %d", res.Code, http.StatusOK)
	}
	if got := res.Header().Get("Access-Control-Allow-Origin"); got != "" {
		t.Errorf("Access-Control-Allow-Origin = %q, want empty when Origin header is absent", got)
	}
}
