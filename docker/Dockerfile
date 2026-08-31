FROM gcc:14-bookworm

WORKDIR /app
COPY src/loglens.cpp .

RUN g++ -std=c++17 loglens.cpp -o /usr/local/bin/loglens

ENTRYPOINT ["/usr/local/bin/loglens"]

# 验收接口：docker run --rm eesast-hw2026-loglens --version
