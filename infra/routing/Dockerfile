# Byahe365 routing: OSRM with the moto-cheapest profile, Mindoro only.
# Built and run by Cloudflare Containers (D35). Rebuild monthly for new map data.
ARG OSRM_TAG=v26.7.0-debian

FROM debian:bookworm-slim AS extract
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl osmium-tool \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /data
# Philippines extract (OpenStreetMap contributors, ODbL), then cut Mindoro island.
RUN curl -fsSL -o ph.osm.pbf https://download.geofabrik.de/asia/philippines-latest.osm.pbf \
    && osmium extract --bbox 120.25,12.15,121.65,13.65 --strategy smart -o mindoro.osm.pbf ph.osm.pbf \
    && rm ph.osm.pbf

FROM ghcr.io/project-osrm/osrm-backend:${OSRM_TAG} AS build
COPY moto-cheapest.lua /opt/moto-cheapest.lua
COPY --from=extract /data/mindoro.osm.pbf /data/mindoro.osm.pbf
RUN osrm-extract -p /opt/moto-cheapest.lua /data/mindoro.osm.pbf \
    && osrm-partition /data/mindoro.osrm \
    && osrm-customize /data/mindoro.osrm \
    && rm /data/mindoro.osm.pbf

FROM ghcr.io/project-osrm/osrm-backend:${OSRM_TAG}
COPY --from=build /data /data
EXPOSE 5000
# MLD algorithm; one small island needs little memory (fits the 1 GiB "basic" instance).
CMD ["osrm-routed", "--algorithm", "mld", "--max-table-size", "200", "/data/mindoro.osrm"]
