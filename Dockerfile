# The playthrough executable in a small Linux image, for unit specs in any CI or locally:
#   docker run --rm -v "$PWD:/project" ghcr.io/blockoutgames/playthrough test
# Built by the release workflow from the release's linux-x86_64 build (the folder holding it is the context).
FROM debian:stable-slim
LABEL org.opencontainers.image.source=https://github.com/BlockoutGames/playthrough
LABEL org.opencontainers.image.description="Playthrough: unit, integration and end-to-end tests for Roblox games"
LABEL org.opencontainers.image.licenses=MIT
COPY playthrough /usr/local/bin/playthrough
WORKDIR /project
ENTRYPOINT ["playthrough"]
CMD ["test"]
