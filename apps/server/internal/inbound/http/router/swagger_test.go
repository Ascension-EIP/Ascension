// @date 2027-01-01
// @file swagger_test.go
// @brief Checks the OpenAPI specification is served and documents every route.
// @project Ascension
// @author Christophe Vandevoir <christophe.vandevoir@epitech.eu>
// @copyright (c) 2027 Ascension
// @status done
package router

import (
	"net/http"
	"regexp"
	"strings"
	"testing"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/testutil/memrepo"
)

// TestSwaggerDocumentsEveryRoute compares the router with the generated specification, both
// ways. When it fails, annotate the handler and run `moon run server:swagger`.
func TestSwaggerDocumentsEveryRoute(t *testing.T) {
	api := newTestAPI(t, memrepo.New())

	var spec struct {
		BasePath string                               `json:"basePath"`
		Paths    map[string]map[string]map[string]any `json:"paths"`
	}
	expect(t, api.do(http.MethodGet, "/swagger/doc.json", "", nil), http.StatusOK, &spec)
	if spec.BasePath != "/v1" {
		t.Errorf("basePath = %q, want /v1", spec.BasePath)
	}

	documented := map[string]bool{}
	for path, operations := range spec.Paths {
		for method := range operations {
			documented[strings.ToUpper(method)+" "+path] = true
		}
	}

	param := regexp.MustCompile(`:(\w+)`)
	for _, route := range api.engine.Routes() {
		path, ok := strings.CutPrefix(route.Path, spec.BasePath)
		if !ok {
			continue // /healthz and /swagger are not part of the versioned API.
		}
		key := route.Method + " " + param.ReplaceAllString(path, "{$1}")
		if !documented[key] {
			t.Errorf("%s is not documented", key)
		}
		delete(documented, key)
	}
	for key := range documented {
		t.Errorf("%s is documented but not routed", key)
	}
}

func TestSwaggerUIIsServed(t *testing.T) {
	api := newTestAPI(t, memrepo.New())

	rec := api.do(http.MethodGet, "/swagger/index.html", "", nil)
	expect(t, rec, http.StatusOK, nil)
	if !strings.Contains(rec.Body.String(), "swagger-ui") {
		t.Error("/swagger/index.html is not the Swagger UI")
	}
}
