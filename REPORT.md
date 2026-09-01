# REPORT.md — LogLens 环境交付设计与验证报告

## Task A：交付边界

### 1. 数据归属划分

| 内容 | 归属 | 管理者 | 何时进入容器视图 | 容器删除后是否保留 |
|---|---|---|---|---|
| 编译器（gcc/g++） | 镜像（基础镜像层） | 镜像构建过程 | build 时 | N/A（镜像不变即存在） |
| 源码 `src/loglens.cpp` | 镜像（COPY 层） | 镜像构建过程 | build 时（仅构建需要，作为构建输入） | N/A |
| 可执行程序 `loglens` | 镜像（RUN 编译产物层） | 镜像构建过程 | build 时生成 | N/A |
| 输入日志 `*.log` | bind mount（只读） | 宿主机用户 | run 时（`-v input:/data/input/input.log:ro`） | 保留（宿主机文件，从未被修改） |
| 输出报告 `report.txt` | bind mount（可写目录） | 宿主机用户 | run 时（`-v reportdir:/data/output`） | **保留**（写在宿主机目录，容器可写层无持久数据） |
| 分析产生的临时状态 | 容器可写层 | Docker | run 时 | 不保留（`--rm` 即弃） |

**不使用 named volume 的理由**：本任务的数据流是「宿主机明确路径 ↔ 单次分析」，输入来自宿主机、报告要回到宿主机指定位置，bind mount 与之天然对应；named volume 适合数据库等由 Docker 管理生命周期的长期数据，这里没有这类数据。

### 2. 为什么是 Docker，而不是 Conda 或虚拟机

- **vs Conda**：Conda 管理的是 Python/包这样的**用户态软件依赖**，不提供文件系统/进程隔离，更不解决「把一个编译好的 C++ 程序连同其构建工具链一起交付」的问题——团队成员仍需每台机器装 gcc、跑编译，环境差异依旧。我们需要的是「复制一份可运行的环境+程序」，这正是镜像的职能。
- **vs 虚拟机**：VM 连内核一起虚拟，启动慢、存储大（GB 级）、分发不便；本任务的隔离需求只是「文件边界（只读输入/可写输出）+ 无宿主机编译器依赖」，共享宿主内核的容器以 ~百 MB 镜像 + 秒级启动即可满足。容器化还让「换日志不换镜像」成为自然的运行时参数而非新的虚拟机镜像。

### 3. 可观察的验收条件（≥4 条，均已验证）

1. **重建性**：删掉镜像后仅凭仓库内容 `bash scripts/build.sh` 能再次得到可用镜像（构建成功退出码 0）。
2. **接口稳定性**：`docker run --rm eesast-hw2026-loglens --version` 精确输出 `loglens 1.0`。
3. **报告正确性**：对 `fixtures/team-alpha.log` 的报告为 `total=6/info=2/warning=2/error=2/other=0`；对 `fixtures/team beta.log` 为 `total=5/info=1/warning=1/error=1/other=2`。
4. **输入不可变**：两次分析前后，两份 fixture 的 sha256 完全一致。
5. **镜像复用**：两次分析之间镜像 ID 不变（无重建发生），且 analyze.sh 中无 `docker build`。
6. **失败语义**：输入不存在/参数不足时脚本以非零码退出且不产生报告。

## Task B：可复现镜像（实现说明）

- 基础镜像 `gcc:14-bookworm`（版本+发行版双锁定）；构建上下文 = 仓库根（build.sh 已 cd 到根）；
- 只 `COPY src/loglens.cpp`（最小构建输入），`RUN g++ -std=c++17 -O2` 编译到 `/usr/local/bin/loglens`；
- `ENTRYPOINT ["/usr/local/bin/loglens"]` exec form + 绝对路径，参数运行时传入；
- `.dockerignore` 排除 `.git`、`fixtures`、`reports`、`audit`、`tests`、`docs`、`*.md`、`.env*`、`*.log`；
- `scripts/build.sh` 只做构建，不含任何运行逻辑。

## Task C：运行时数据流（实现说明）

`scripts/analyze.sh <input> <report>`：

1. 参数个数与输入存在性校验（`set -euo pipefail`，失败非零退出）；
2. 输入转绝对路径，**单文件只读挂载**到 `/data/input/input.log:ro`；
3. `mkdir -p` 报告目录后**目录级可写挂载**到 `/data/output`（挂目录而非单文件：单文件 bind mount 要求目标先存在，否则 Docker 创建的是目录，程序会拿到 `is a directory` 错误）；
4. `docker run --rm`，路径全程双引号（空格安全），容器内参数为 `/data/input/input.log /data/output/<basename>`；
5. 无任何 build 调用；连续对不同日志运行复用同一镜像。

## 验证证据（实际运行记录）

- `bash tests/verify.sh`：**全部检查 PASS**（含静态约束、构建、--version、两份报告内容、空格路径、输入哈希不变、镜像 ID 复用、错误输入非零、运行时数据不进镜像）。
- `docker image inspect --format '{{.Id}}'`：两次分析前后镜像 ID 相同 → 第二次分析未触发重建。
- `docker history eesast-hw2026-loglens`：COPY 层仅含 src/loglens.cpp（约 2KB），fixtures/reports/audit/tests 均未进入镜像。
- `sha256sum fixtures/*.log` 分析前后一致。

## 可选挑战（实验记录）

1. **多阶段构建**：验证可行——builder 用 `gcc:14-bookworm` 编译，最终阶段可退到 `debian:bookworm-slim`（或继续用 gcc 基础镜像但只拷贝二进制层）。未作为默认实现的原因：任务锚定单一基础镜像的静态检查（`FROM gcc:14-bookworm` 需为主指令）与教学契约优先，故记为实验。
2. **非 root 运行**：`docker run --user "$(id -u):$(id -g)"` 在本机 WSL 环境验证可写报告目录成功（挂载目录对当前用户可写）；未进基础交付的原因：跨平台（尤其 macOS/Windows Docker Desktop）UID 映射行为差异较大，为保持脚本可移植性记录于此。
3. **OCI 标注**：可在 Dockerfile 加 `LABEL org.opencontainers.image.source=... org.opencontainers.image.revision=<git-sha>`，构建时 `--build-arg` 注入提交号；记录为后续改进。
4. **缓存对比**：修改 `src/loglens.cpp` → COPY 层缓存失效，重新编译（镜像 ID 变）；仅改 fixtures 或 analyze.sh → 构建完全走缓存（镜像 ID 不变）。这印证了「运行时数据与镜像解耦」的设计目标。
