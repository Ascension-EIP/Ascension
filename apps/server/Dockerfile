FROM golang:1.27-alpine AS go-builder
WORKDIR /app

COPY go.mod go.sum ./
RUN go mod download

COPY cmd/ cmd/
COPY internal/ internal/
COPY docs/swagger/ docs/swagger/
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
	go build \
	-ldflags="-s -w" \
	-o server \
	cmd/server/main.go
# Same image for the cron jobs (expired sessions and videos): run it with `./cron`.
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
	go build \
	-ldflags="-s -w" \
	-o cron \
	cmd/cron/main.go


FROM alpine:3.25
WORKDIR /app

RUN addgroup -g 1000 bob && adduser -D -u 1000 -G bob bob

COPY migrations migrations
COPY --from=go-builder --chown=bob:bob /app/server ./server
COPY --from=go-builder --chown=bob:bob /app/cron ./cron

USER bob

EXPOSE 8080

ENV GIN_MODE=release
ENTRYPOINT ["./server"]
