FROM rocker/r-ver:4.4.3

# Upgrade the Ubuntu headers flagged by Trivy when installing dependencies.
# Pandoc renders the HTML report. Keep time zone data for Berlin timestamps.
RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get upgrade -y \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    pandoc tzdata libcurl4-openssl-dev libssl-dev libxml2-dev zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*

# Install dependencies before copying code so edits can reuse this layer.
RUN Rscript -e 'pkgs <- c("DBI", "duckdb", "readr", "readxl", "dplyr", "knitr", "rmarkdown", "htmltools"); install.packages(pkgs); stopifnot(all(vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)), rmarkdown::pandoc_available())'

WORKDIR /app
COPY main.R report.Rmd ./
COPY r-scripts/*.R ./r-scripts/
COPY docs/tracer_reference.xlsx docs/orpha_hierarchy_2026.csv ./docs/

ENV LABRADOR_DATA_DIR=/data \
    LABRADOR_OUTPUT_DIR=/output \
    LABRADOR_WORK_DIR=/work \
    LABRADOR_USE_DUMMY_DATA=false \
    TZ=Europe/Berlin \
    HOME=/tmp/labrador

# Create a non-root user and group and assign directory ownership
RUN groupadd --gid 1000 labrador \
    && useradd --uid 1000 --gid labrador --no-create-home \
       --home-dir "$HOME" --shell /usr/sbin/nologin labrador \
    && mkdir -p /data /output /work "$HOME/.duckdb" \
    && chown -R labrador:labrador /output /work "$HOME"

USER 1000:1000
CMD ["Rscript", "main.R"]