# LogLens 交付报告

> 姓名：赵奕然
>
> 班级：无56
>
> 操作系统与 CPU 架构：Windows11，x64-based PC（使用Linux系统的wsl命令行，Ubuntu22.04）
>
> Docker 版本：29.6.1

## 1. 交付边界

### 1.1 数据与环境归属

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像（`gcc:14-bookworm` 基础镜像） | 镜像构建过程 / Docker | 构建阶段 | 保留在镜像中 | 编译器属于固定环境，交付契约要求成员无需在宿主机安装编译器 |
| `loglens.cpp` | 镜像（构建输入） | 镜像构建过程 / 仓库 | 构建阶段 | 随镜像保留 | 源码在构建时经 `COPY` 进入镜像，编译后容器可直接运行 |
| `loglens` 可执行程序 | 镜像（`/usr/local/bin/loglens`） | 镜像构建过程 | 构建阶段 | 随镜像保留 | 稳定可执行路径，作为容器默认入口 |
| 输入日志 | bind mount（只读） | 宿主机用户 / `analyze.sh` | 运行阶段 | 保留在宿主机 | 运行时输入不应进入镜像；换日志不需要重建镜像 |
| 输出报告 | bind mount（可写目录） | 宿主机用户 / `analyze.sh` | 运行阶段 | 保留在宿主机 | 报告由宿主机管理，容器使用 `--rm` 结束后仍应存在 |
| named volume | 不使用 | — | — | — | 报告需要落在宿主机明确路径，生命周期由宿主机管理；不需要 Docker 管理持久卷或在容器间共享 |

### 1.2 工具选择

选用 Docker 是因为交付物是"程序 + 运行环境"的整体契约：编译器和可执行程序被固定进镜像，任何成员只要安装 Docker 就能用同一镜像处理不同日志，无需安装或对齐编译器版本。

- 只发送 Conda 环境能管理软件包版本，但不提供进程/网络隔离，也不承诺可执行程序在任意机器上的运行视图一致；仍要求成员自行安装并激活环境，环境与仓库代码的对应关系也更容易漂移。
- 只发送一台完整虚拟机隔离彻底，但需要交付/维护整个 Guest OS，镜像体积和启动成本高，与本作业"复用同一镜像、随时更换运行时输入"的目标不匹配。

Docker 处在中间：固定用户态环境与依赖，同时让运行时数据通过挂载进出，构建一次、运行多次。

### 1.3 可观察验收条件

1. `docker run --rm eesast-hw2026-loglens --version` 输出 `loglens 1.0`，退出码为 0；
2. 对 `fixtures/team-alpha.log` 与 `fixtures/team beta.log` 各运行一次分析，报告内容分别与预期逐行一致；
3. 两次分析前后输入文件的 SHA-256 不变（输入只读、未被容器修改）；
4. 两次分析使用同一个镜像 ID（第二次分析不触发重建）；
5. 容器使用 `--rm` 结束删除后，宿主机报告文件仍存在；
6. 输入文件不存在或参数不足时，脚本返回非零退出码。

## 2. 镜像构建

### 2.1 构建上下文

- build context：仓库根目录（`scripts/build.sh` 以仓库根目录作为 `docker build` 的最后一个参数）；
- Dockerfile 位置：`docker/Dockerfile`，通过 `-f` 指定；
- `COPY` 的源路径相对于 build context，因此写 `COPY src/loglens.cpp ./`，只声明构建真正需要的输入；
- `.dockerignore` 排除了 `.git`、`fixtures/`、`reports/`、`audit/`、`tests/`、`scripts/`、`.env` 及 `*.log`，确保运行时数据和审查材料不进入构建上下文，也避免无关文件膨胀镜像。

### 2.2 构建期与运行期

- 构建：`COPY src/loglens.cpp` 与 `RUN g++` 将源码编译成 `/usr/local/bin/loglens`，结果进入镜像；
- 运行：`ENTRYPOINT` 启动编译好的 `loglens`，输入与报告路径由 `docker run` 传入的挂载决定；
- 日志属于运行时输入，通过 bind mount 在每次运行时提供，因此处理新日志不需要重新构建镜像，也不需要宿主机安装编译器。

### 2.3 镜像证据

实际执行结果：

```text
[+] Building 2.9s (9/9) FINISHED
[2/4] WORKDIR /app
[3/4] COPY src/loglens.cpp ./
[4/4] RUN g++ -std=c++17 -O2 loglens.cpp -o /usr/local/bin/loglens
=> naming to docker.io/library/eesast-hw2026-loglens:latest
```

```text
$ docker run --rm eesast-hw2026-loglens --version
loglens 1.0
```

`tests/verify.sh` 中与镜像有关的项目全部通过：`PASS 得到镜像 ID`、`PASS 两份输入复用同一镜像`、`PASS 运行时输入未进入镜像`（容器内未找到 `team-alpha.log` 或 `team beta.log`）。

## 3. 运行时数据流

### 3.1 数据流

```text
宿主机 fixtures/team-alpha.log
        │  docker run -v <文件>:/data/input.log:ro
        ▼
容器 /data/input.log
        │  /usr/local/bin/loglens 读取并统计
        ▼
容器 /data/reports/alpha.txt
        │  输出目录 bind mount 回宿主机
        ▼
宿主机 reports/alpha.txt（容器 --rm 删除后仍存在）
```
（图由AI生成）
输入文件被单独、只读地挂载；报告目录以可写 bind mount 挂载；容器本身不持有日志数据。

### 3.2 不变量

验证证据（`tests/verify.sh` 输出）：

```text
PASS  处理 team-alpha.log
PASS  alpha 报告
PASS  处理带空格的输入与输出路径
PASS  beta 报告
PASS  两份输入复用同一镜像
PASS  输入日志保持不变
```

两份报告的实际内容：

```text
reports/alpha.txt:     total=6 / info=2 / warning=2 / error=2 / other=0
reports/beta report.txt: total=5 / info=1 / warning=1 / error=1 / other=2
```

输入文件在两次分析前后的 SHA-256 不变，镜像 ID 未变化，`team beta.log` 与 `beta report.txt` 等带空格路径均正常。

### 3.3 失败行为

- 参数不足：`analyze.sh` 输出用法并返回 2；
- 输入文件不存在：输出错误并返回 2，不启动分析容器；
- 报告目录不可写/创建失败：`mkdir -p` 或容器内程序写报告失败，脚本以非零状态退出；
- 程序本身失败：`docker run` 的非零退出码会直接向外传递（脚本使用 `set -e`）。

实际验证了其中两项：

- 输入不存在：`bash scripts/analyze.sh fixtures/not-found.log reports/should-not-exist.txt` 返回非零状态，`tests/verify.sh` 对应项 `PASS 不存在的输入返回非零状态`；
- 参数不足：`analyze.sh` 输出用法后以状态码 2 退出（`set -euo pipefail` 保证错误向外传递）。

## 4. 可复现性结论

另一位同学拿到仓库后的重建顺序：

```bash
bash scripts/build.sh
docker run --rm eesast-hw2026-loglens --version
bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt
bash tests/verify.sh
```

仍然依赖的宿主机条件：可用的 Docker Engine/Desktop、能够拉取 `gcc:14-bookworm` 的网络、与镜像匹配的 CPU 架构。Docker 不能固定的是宿主机内核、硬件/驱动、运行时传入的环境变量，以及 bind mount 中宿主机文件自身的状态。

## 5. 可选挑战
