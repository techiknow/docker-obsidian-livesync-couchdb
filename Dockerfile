FROM docker.io/couchdb:3.5.1

# Add metadata labels for Docker Hub integration
LABEL org.opencontainers.image.title="CouchDB for Obsidian LiveSync"

# Install dependencies
RUN apt-get update && apt-get install -y \
    curl \
    ca-certificates \
    unzip \
    && rm -rf /var/lib/apt/lists/*

# Install Deno (only needed at build time)
RUN curl -fsSL https://deno.land/install.sh | sh

# Add Deno to the PATH
ENV PATH="/root/.deno/bin:$PATH"

# Verify Deno installation
RUN deno --version

# Set a working directory
WORKDIR /scripts

# Copy the TypeScript script into the container
COPY couchdb-setup.ts .
# Copy the couchdb setup scripts
COPY couchdb-init.sh .
COPY generate_setupuri.ts .

# Make scripts executable
RUN chmod +x /scripts/couchdb-init.sh

# Update the couchDB config from the couchdb-init script provided by the plugin maintainer
# Use specific permissions instead of -A flag
RUN deno run --allow-read --allow-write /scripts/couchdb-setup.ts

# Copy and set up the entrypoint script, runs couchdb-init.sh 
COPY docker-entrypoint-init.sh /docker-entrypoint-init.sh
RUN chmod +x /docker-entrypoint-init.sh

# Remove Deno after build (optional - saves space but breaks if you need it at runtime)
# RUN rm -rf /root/.deno

# Add healthcheck
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
  CMD curl -f http://localhost:5984/_up || exit 1

# Expose CouchDB port (host mapping uses COUCHDB_PORT in docker-compose)
EXPOSE 5984

# Use our custom entrypoint
ENTRYPOINT ["/docker-entrypoint-init.sh"]
CMD ["/opt/couchdb/bin/couchdb"]