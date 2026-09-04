# LogLens 交付报告

> 姓名：豆梓宁
>
> 班级：无57
>
> 操作系统与 CPU 架构：Windows 11 + WSL2（Ubuntu 22.04.5 LTS），x86_64（linux/amd64）
>
> Docker 版本：Docker 29.1.3（docker.io，来自 Ubuntu 22.04 官方源）

## 1. 交付边界

### 1.1 数据与环境归属

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器（gcc/g++） | 镜像 | 镜像构建过程 | 构建期（`FROM gcc:14-bookworm`） | 保留（位于只读镜像层） | 编译器属于固定环境，进入镜像后成员无需在本机安装编译器 |
| `loglens.cpp` | 镜像 | 仓库版本控制 | 构建期（`COPY src/loglens.cpp`） | 保留 | 它是构建输入，只把这一份源码复制进镜像 |
| `loglens` 可执行程序 | 镜像 | 镜像构建过程 | 构建期（`RUN g++ ... -o /app/loglens`） | 保留 | 编译产物固定在镜像中，容器启动直接执行它 |
| 输入日志 | bind mount（只读 `:ro`） | 宿主机用户 | 运行期（`-v 输入:/data/input.log:ro`） | 保留（文件本就在宿主机） | 日志持续变化、属运行时输入，不应进入镜像；只读挂载防止容器破坏数据 |
| 输出报告 | bind mount（报告目录，可写） | 宿主机用户 | 运行期（`-v 目录:/data/report`） | 保留（已写回宿主机） | 契约要求报告由宿主机管理、容器结束后仍存在 |
| （不使用）容器可写层 | — | Docker | 运行期的临时变化 | 不保留（随容器删除） | 只保存某次运行的临时状态，不承载交付数据 |
| （不使用）named volume | — | Docker | 运行期 | 保留 | 报告必须落在宿主机明确路径上；named volume 路径由 Docker 管理、不透明，无法直接交给团队 |

### 1.2 工具选择

本次交付的不是“帮我分析一次”，而是“任何成员都能用同一份镜像处理变化中的日志”。Docker 用只读镜像固定 `gcc:14-bookworm` 与编译产物，用 bind mount 划出运行时输入/输出的边界，正好满足“环境固定、输入可变、报告回写宿主机”。

不使用 Conda：Conda 管理的是软件包与用户态环境，不提供进程/文件系统隔离，也无法把系统级 gcc 工具链与可执行程序的启动方式一并分发；其他成员拿到环境文件后仍需自行解决系统级依赖，做不到“宿主机不需要编译器”。

不使用完整虚拟机：每台虚拟机需要运行完整 Guest OS，体积大、启动与分发成本高；环境靠快照/手工维护，难以像 Dockerfile 一样进入版本控制并被审查，也不适合“换一份日志就分析一次”的轻量数据流。

Docker 不能固定镜像外部的因素（宿主内核、CPU 架构、挂载目录权限），但这些外部条件在本任务的交付边界之外，因此 Docker 是最匹配的工具。

### 1.3 可观察验收条件

1. `bash scripts/build.sh` 能从仓库重建镜像；随后 `docker run --rm eesast-hw2026-loglens --version` 退出码为 0 且输出 `loglens 1.0`。
2. 依次用两份日志运行 `bash scripts/analyze.sh` 后：`reports/alpha.txt` 内容为 `total=6 / info=2 / warning=2 / error=2 / other=0`；`reports/beta report.txt` 内容为 `total=5 / info=1 / warning=1 / error=1 / other=2`（第二条含带空格路径）。
3. 分析前后对 `fixtures/team-alpha.log` 与 `fixtures/team beta.log` 计算 `sha256sum`，两次哈希相同（输入未被修改）。
4. 两次分析之间用 `docker image inspect --format '{{.Id}}'` 读取镜像 ID，二者相同（第二次分析没有重建镜像）。
5. 使用 `--rm` 的容器结束后，`reports/` 下报告仍存在。
6. 镜像内 `find / -name 'team-alpha.log'` 无结果；`bash tests/verify.sh` 中“运行时输入未进入镜像”通过。

## 2. 镜像构建

### 2.1 构建上下文

build context 是仓库根目录（`scripts/build.sh` 中的 `ROOT_DIR`）；Dockerfile 位于 `docker/Dockerfile`。`COPY` 的源路径相对 build context 解析，而不是相对 Dockerfile 所在目录——这是讲义“纸面错误案例”强调过的要点，所以 Dockerfile 用 `COPY src/loglens.cpp` 从仓库根取源码。

`.dockerignore` 排除了 `.git/`、`fixtures/`、`reports/`、`audit/`、`tests/`、`.env`，把进入上下文的文件压到最小（本次构建上下文仅 26.11 kB），同时保证日志与审查材料永远不会出现在镜像内容中。

### 2.2 构建期与运行期

构建期（只发生一次）：`FROM` 引入固定编译器 → `WORKDIR /app` → `COPY` 复制源码 → `RUN g++` 编译出 `/app/loglens` → `ENTRYPOINT` 记录容器主程序。

运行期（每次分析）：容器以 `/app/loglens` 为入口，输入/输出路径作为 `docker run` 末尾追加的参数传入，宿主机文件通过 bind mount 映射进容器。

日志从未在构建期进入镜像、只在运行期经挂载出现，因此更换日志只需再次运行容器，不需要重新构建镜像。

### 2.3 镜像证据

- 构建输出：`Step 1/5 : FROM gcc:14-bookworm ... Step 5/5 : ENTRYPOINT ["/app/loglens"]`，`Successfully built fb8621843919`，`Successfully tagged eesast-hw2026-loglens:latest`。
- 镜像 ID：`sha256:fb86218439190701dfe9bb3ab7498d8e622c66a65ef5057aa50ff56a149fa5b1`。
- 版本接口：`docker run --rm eesast-hw2026-loglens --version` → `loglens 1.0`。
- 运行时数据未进入镜像：`verify.sh` 中“运行时输入未进入镜像”检查（在镜像内执行 `find /` 查找 fixtures 日志）通过；`reports/`、`audit/`、`tests/` 已在 `.dockerignore` 中排除且从未被 `COPY`。

## 3. 运行时数据流

### 3.1 数据流

```
宿主机 fixtures/team-alpha.log
   │  只读 bind mount（-v 文件:/data/input.log:ro）
   ▼
容器视图 /data/input.log ──► /app/loglens（镜像内固定程序）
   │  分析结果写入
   ▼
容器视图 /data/report/alpha.txt   （-v 报告目录:/data/report，可写 bind mount）
   │  容器退出（--rm 自动删除）
   ▼
宿主机 reports/alpha.txt（报告保留在宿主机）
```

### 3.2 不变量

- **alpha 报告内容**：`cat reports/alpha.txt` 输出 `total=6 / info=2 / warning=2 / error=2 / other=0`，与验收一致。
- **beta 报告内容（带空格路径）**：`bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"` 后 `cat "reports/beta report.txt"` 输出 `total=5 / info=1 / warning=1 / error=1 / other=2`。
- **两份日志复用同一镜像**：`verify.sh` 在两次 analyze 前后读取镜像 ID 均为 `sha256:fb86218439190701dfe9bb3ab7498d8e622c66a65ef5057aa50ff56a149fa5b1`（对应检查 PASS），第二次分析没有触发任何构建。
- **输入未被修改**：分析后 `sha256sum fixtures/team-alpha.log` = `8fbbbf4590aa737387d9686473d4b6655f26275808ea0e302ec67d13af2871db`，`sha256sum "fixtures/team beta.log"` = `29dffe94cf8346f244411b645b118796b900b59bb53f4e6c021593335208dd2b`（verify 的“输入日志保持不变”PASS）。
- **容器删除后报告仍在**：analyze 使用 `--rm`，容器退出即删除；随后 `reports/alpha.txt`（41 字节）与 `reports/beta report.txt`（41 字节）仍存在于宿主机。
- **不留停止状态容器**：每次 analyze 的容器均以 `--rm` 运行，结束后 `docker ps -a` 无残留容器。

### 3.3 失败行为

- **参数不足**：打印 `Usage: scripts/analyze.sh <input.log> <report.txt>` 到 stderr，退出码 2。
- **输入不存在**：打印 `Input file does not exist: …` 到 stderr，退出码 2。`verify.sh` 的“不存在的输入返回非零状态”检查实际触发并通过。
- **容器内程序失败**：`loglens` 无法写报告时返回非零（源码定义返回码 4），`docker run` 会把该退出码透传，脚本在 `set -e` 下以非零状态结束。
- 报告目录在分析前自动 `mkdir -p`，无需预先创建。

## 4. 可复现性结论

另一位同学拿到仓库后的重建与验证顺序：

1. 安装 Docker（Desktop 或 Engine），确认可访问镜像仓库；
2. `git clone` 本仓库；
3. `bash scripts/build.sh`（构建 `eesast-hw2026-loglens`，编译在镜像内完成）；
4. `bash tests/verify.sh`（自动验收，全 PASS 表示交付边界自洽）。

仍依赖宿主机的外部条件：Docker 引擎可用、能拉取 `gcc:14-bookworm`、bind mount 语义与文件权限、CPU 架构（linux/amd64）。Docker 固定的是用户态环境（编译器、依赖、可执行程序、容器入口），无法固定宿主 Linux 内核、CPU 架构与挂载目录权限——这与讲义“Docker 能保证什么”一节对边界的描述一致。

## 5. 可选挑战

本提交未实现可选挑战项（多阶段构建去除编译器、非 root 用户、OCI 标注等）。若后续补充，需要追加说明其对交付边界的改变（例如最终镜像不再包含编译器）及对应的验证证据。

