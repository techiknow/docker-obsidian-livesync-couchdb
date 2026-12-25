FROM docker.io/couchdb:3.5.1

# Install OS dependencies and Deno (retained at runtime for generate_setupuri.ts)
RUN apt-get update && apt-get install -y --no-install-recommends \
      curl \
      ca-certificates \
      unzip \
    && curl -fsSL https://deno.land/install.sh | sh \
    && /root/.deno/bin/deno --version \
    && rm -rf /var/lib/apt/lists/*

ENV PATH="/root/.deno/bin:$PATH"

WORKDIR /scripts

# Copy setup, init, and URI-generation scripts
COPY couchdb-setup.ts couchdb-init.sh generate_setupuri.ts ./
COPY docker-entrypoint-init.sh /docker-entrypoint-init.sh

# Make scripts executable and apply Obsidian LiveSync CouchDB configuration
RUN chmod +x /scripts/couchdb-init.sh /docker-entrypoint-init.sh \
    && deno run --allow-read --allow-write /scripts/couchdb-setup.ts

# Stamp build version after cacheable layers so GIT_HASH changes do not bust build cache
ARG GIT_HASH=local
ENV GIT_HASH=${GIT_HASH}
LABEL org.opencontainers.image.title="CouchDB for Obsidian LiveSync" \
      org.opencontainers.image.revision="${GIT_HASH}"

HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
  CMD curl -fsS http://127.0.0.1:5984/_up || exit 1

EXPOSE 5984

# Note: Upstream /docker-entrypoint.sh runs as root to chown /opt/couchdb/data,
# then drops privileges to the non-root `couchdb` user via gosu.
ENTRYPOINT ["/docker-entrypoint-init.sh"]
CMD ["/opt/couchdb/bin/couchdb"]
