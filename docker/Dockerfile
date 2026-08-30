FROM gcc:14-bookworm
WORKDIR /app
COPY src/loglens.cpp ./src/
RUN g++ -O2 src/loglens.cpp -o loglens
ENTRYPOINT ["/app/loglens"]
# TODO 1：设置构建工作目录，只复制 src/loglens.cpp。
# TODO 2：在构建阶段编译程序，并放到稳定的可执行路径。
# TODO 3：使用 exec form，把 loglens 设置为容器入口。

# 验收接口：docker run --rm eesast-hw2026-loglens --version
