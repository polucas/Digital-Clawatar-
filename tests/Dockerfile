FROM ubuntu:22.04

RUN apt-get update && \
    apt-get install -y --no-install-recommends bash curl jq python3 && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /skill

# Copy scripts, references, and tests
COPY scripts/    scripts/
COPY references/ references/
COPY SKILL.md    SKILL.md
COPY tests/      tests/

RUN chmod +x scripts/*.sh tests/*.sh tests/mock-server.py

CMD ["bash", "tests/run-tests.sh"]
