FROM docker.io/denoland/deno:2.7.11

WORKDIR /app

# Copy the test and setup files
COPY test-compatibility.ts .
COPY couchdb-setup.ts .
COPY couchdb-init.sh .
COPY deno.json .

# Pre-cache dependencies
RUN deno cache test-compatibility.ts

# Make the script executable
RUN chmod +x test-compatibility.ts

CMD ["deno", "run", "--allow-read", "test-compatibility.ts"]