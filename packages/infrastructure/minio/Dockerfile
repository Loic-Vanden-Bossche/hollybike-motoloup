# The upstream security release is source-only. Keep the build context empty.
FROM golang:1.26-alpine@sha256:4d2cf55d41880773be5cf6ad35fbdd53d3555d44e476a7892594482eac973bbe AS build
WORKDIR /src
ENV CGO_ENABLED=0 GOTOOLCHAIN=local GOMAXPROCS=2 GOMEMLIMIT=1450MiB
RUN wget -qO /tmp/minio.tgz https://codeload.github.com/minio/minio/tar.gz/9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a \
    && echo '45521908307306e925c98d629e1c17d78c8b72b6ee242b1bfb1409f7d8ee5841  /tmp/minio.tgz' | sha256sum -c - \
    && tar -xzf /tmp/minio.tgz --strip-components=1
# Match buildscripts/gen-ldflags.go without requiring a Git checkout.
RUN go build -mod=readonly -trimpath -tags kqueue -ldflags="\
    -s -w \
    -X github.com/minio/minio/cmd.Version=2025-10-15T17:29:55Z \
    -X github.com/minio/minio/cmd.ReleaseTag=RELEASE.2025-10-15T17-29-55Z \
    -X github.com/minio/minio/cmd.CommitID=9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a \
    -X github.com/minio/minio/cmd.ShortCommitID=9e49d5e7a648 \
    -X github.com/minio/minio/cmd.CopyrightYear=2025" -o /usr/bin/minio . \
    && go mod verify

FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf
LABEL org.opencontainers.image.source="https://github.com/minio/minio" \
      org.opencontainers.image.revision="9e49d5e7a648f00e26f2246f4dc28e6b07f8c84a" \
      org.opencontainers.image.version="RELEASE.2025-10-15T17-29-55Z" \
      org.opencontainers.image.licenses="AGPL-3.0-only"
COPY --from=build /src/LICENSE /usr/share/licenses/minio/LICENSE
COPY --from=build /usr/bin/minio /usr/bin/minio
RUN addgroup -g 1000 minio && adduser -D -u 1000 -G minio minio \
    && mkdir /data && chown minio:minio /data
USER 1000:1000
ENV HOME=/home/minio
EXPOSE 9000 9001
ENTRYPOINT ["/usr/bin/minio"]
CMD ["server", "/data"]
