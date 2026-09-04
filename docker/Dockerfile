# EESAST-hw2026-docker Task B：可重建镜像
# 基础镜像固定标签，编译器版本可复现
FROM gcc:14-bookworm

# 镜像内统一工作目录
WORKDIR /app

# build context = 仓库根目录；只复制构建真正需要的源码，不使用宽泛 COPY . .
COPY src/loglens.cpp /app/src/loglens.cpp

# 构建期编译，可执行文件写入镜像；宿主机不需要安装任何 C++ 编译器
RUN g++ -std=c++17 /app/src/loglens.cpp -o /app/loglens

# exec form 入口：容器主程序就是 loglens；
# 运行时输入/输出路径作为参数在 docker run 命令末尾追加
ENTRYPOINT ["/app/loglens"]
