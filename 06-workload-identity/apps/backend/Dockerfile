# Backend service Dockerfile
# Builds a simple Go HTTP server that uses SPIFFE identity for mTLS

FROM golang:1.22-alpine AS builder
WORKDIR /app
COPY main.go .
RUN go build -o /backend main.go

FROM alpine:3.19
RUN apk add --no-cache ca-certificates curl
COPY --from=builder /backend /usr/local/bin/backend
ENTRYPOINT ["/usr/local/bin/backend"]
