# Built by GoReleaser (see dockers_v2 in .goreleaser.yml): the build context
# contains the released binaries under <os>/<arch>/, so nothing is compiled here.
FROM alpine:3.24
ARG TARGETPLATFORM
# gsemver shells out to git. In CI, the repository mounted in the container is
# often owned by another user, which git rejects unless declared safe.
RUN apk add --no-cache ca-certificates git \
    && git config --system --add safe.directory '*'
COPY $TARGETPLATFORM/gsemver /usr/local/bin/gsemver
# No ENTRYPOINT: CI runners such as GitLab need to start a shell in the image.
CMD ["gsemver"]
