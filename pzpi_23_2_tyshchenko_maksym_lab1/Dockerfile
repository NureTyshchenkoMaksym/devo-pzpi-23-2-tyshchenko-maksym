FROM debian:12-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends bash coreutils findutils grep passwd procps systemd \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /lab
COPY code/ /lab/code/
RUN chmod +x /lab/code/*.sh
CMD ["bash", "/lab/code/run_lab.sh", "--output", "/evidence"]
