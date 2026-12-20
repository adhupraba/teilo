# syntax=docker/dockerfile:1

# Multi-stage static build of the Teilo server. Schema migrations are embedded
# in the binary through the migrations package's embedded filesystem, so no
# migration files need to be copied into the final image.
FROM golang:1.27.5-alpine@sha256:8a75a689dd0c842764e6df05ff6d8a06fd2c2824f3668352f747bef28e6b39fa AS build

WORKDIR /src

ARG VERSION=0.1.0

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build \
    -trimpath \
    -ldflags="-s -w -X main.version=${VERSION}" \
    -o /out/teilo ./cmd/teilo

# Distroless static includes CA certificates and the nonroot user. The digest
# below is the multi-arch manifest list digest for static-debian12:nonroot.
FROM gcr.io/distroless/static-debian12:nonroot@sha256:afa5c872c891853ca7fcf1f12c3edb23f7eeef36189728842dd51042ff57f7ab

COPY --from=build /out/teilo /teilo

EXPOSE 8080
USER nonroot
ENTRYPOINT ["/teilo"]
CMD ["serve"]
