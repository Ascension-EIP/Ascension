---
id: ff864812-b4c3-4506-bb44-acefe8422a84
---

:::success
**Version:** 2.0
:::

---

# Swagger / OpenAPI

The Go server publishes its OpenAPI 2.0 specification and an interactive page, Swagger UI, to read and try every route. Both are generated from comments above the handlers by [swaggo/swag](https://github.com/swaggo/swag) and served by [gin-swagger](https://github.com/swaggo/gin-swagger).

The explanations, examples and business rules of each route stay in the [API routes reference](./api-routes.md).

---

## Where to find it

| Content | Local URL |
| --- | --- |
| Swagger UI | `http://localhost:8080/swagger/index.html` |
| OpenAPI JSON | `http://localhost:8080/swagger/doc.json` |

The same paths exist on every deployed server. The JSON file is also versioned in `apps/server/docs/swagger/swagger.json`, to import it in Postman or to generate a client.

### Calling a protected route

1. Run `POST /auth/login` from the page and copy the `access_token` of the answer.
2. Click **Authorize** and type `Bearer`, a space, then the token.
3. Run any route. A `401` means the token is missing or has expired.

---

## Route groups

| Tag | Base path |
| --- | --- |
| **Auth** | `/v1/auth` |
| **Users** | `/v1/users`, admin only |
| **Videos** | `/v1/videos` |
| **Analysis** | `/v1/analysis` |
| **Advices** | `/v1/advices` |
| **Profile** | `/v1/profile` |
| **Sessions** | `/v1/sessions` |
| **Community** | `/v1/friends`, `/v1/users/search`, `/v1/feed` |

`GET /healthz` is outside `/v1`, the base path of the specification, so it is not in it. It is described in the [API routes reference](./api-routes.md).

---

## Documenting a route

### Step 1: annotate the handler

Write the annotations under the usual comment of the handler, in `internal/inbound/http/handler/`:

```go
// RemoveExample deletes an example (DELETE /v1/examples/:id).
//
//	@Summary	Delete an example
//	@Tags		Examples
//	@Produce	json
//	@Security	Bearer
//	@Param		id	path	string	true	"Example ID"	format(uuid)
//	@Success	204	"Example deleted"
//	@Failure	400	{object}	response.Error	"Invalid identifier"
//	@Failure	401	"Missing or invalid access token"
//	@Router		/examples/{id} [delete]
```

- `@Router` leaves out `/v1` and writes the parameters as `{id}`, not `:id`.
- Declare the statuses the route really answers. Several errors still answer `500` instead of `404`, `409` or `422`: the annotations say so, and change with the fix.

### Step 2: check the DTOs

The schemas come from the `json` tags of `dto/request/` and `dto/response/`. Two cases need help:

| Case | Solution |
| --- | --- |
| A type swag cannot read, such as `uuid.UUID` | A `replace` line in `apps/server/.swaggo` |
| A `request.Optional[T]` field | A `swaggertype:"string"` tag on the field |

### Step 3: regenerate

```bash
moon run server:swagger
```

Commit the changes of `docs/swagger/` with the route. Never edit these files by hand.

### Step 4: run the tests

`moon run server:test` compares the router with the specification. It fails when a route is not documented, or when a documented route no longer exists.

:::warning
The test does not compare the fields of the DTOs. After changing only a DTO, regenerate the specification too.
:::
