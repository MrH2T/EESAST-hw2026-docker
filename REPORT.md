# LogLens 交付报告

> 姓名：李易臻
>
> 班级：秀钟31
>
> 操作系统与 CPU 架构：Windows 11，x86_64/amd64
>
> Docker 版本：29.7.2

## 1. 交付边界

### 1.1 数据与环境归属

完成下表。位置从镜像、容器可写层、bind mount、named volume 中选择；不使用的选项也要解释为什么不需要。

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像 | 基础镜像维护者与镜像构建者 | 镜像构建阶段进入镜像，容器创建时随镜像可见 | 是，删除容器不会删除镜像 | 编译器属于固定构建环境。将其固定在 `gcc:14-bookworm` 中，可以避免依赖宿主机的编译器版本和系统库 |
| `loglens.cpp` | 镜像 | 仓库维护者与镜像构建者 | `docker build` 时从 build context 复制进镜像 | 是，仍保留在镜像中 | 源码是生成固定程序的构建输入，应在构建阶段使用，而不是在每次分析日志时挂载或重新编译 |
| `loglens` 可执行程序 | 镜像 | 镜像构建者，由 Dockerfile 编译生成 | 镜像构建阶段由 `g++` 编译产生，容器创建时随镜像可见 | 是，仍保留在镜像中 | 它是需要交付和复用的固定程序，使用者应当能直接通过镜像入口运行，而不必在宿主机编译 |
| 输入日志 | bind mount | 宿主机用户 | 执行 `docker run`、创建容器时以只读方式挂载 | 是，原文件保留在宿主机 | 日志是每次运行可能更换的数据，不应写入镜像；只读挂载还能阻止容器修改原始输入 |
| 输出报告 | bind mount | 宿主机用户 | 报告目录在容器创建时以可写方式挂载，报告文件在程序运行时生成 | 是，报告保留在宿主机 | 报告需要由宿主机管理，并在使用 `--rm` 删除容器后继续存在，因此不能只写入容器可写层 |

本方案不使用容器可写层保存需要交付的数据，因为容器使用 `--rm` 删除后，可写层中的内容不会保留。也不使用 named volume，因为输入和报告都需要由宿主机按照明确路径管理，bind mount 更符合脚本接口和交付契约。

### 1.2 工具选择

为什么这项交付使用 Docker？只发送 Conda 环境或完整虚拟机分别会增加什么缺口或代价？

本项目使用 Docker，是因为交付对象不只是若干软件包，还包括固定的 Linux 用户空间、GCC 编译器版本、源码编译步骤、可执行程序位置和默认入口。Dockerfile 可以将这些内容描述为可重建的镜像。其他成员只需要 Docker 和仓库内容，就能在不安装宿主机 C++ 编译器的情况下构建并运行 LogLens。

Docker 还可以明确区分固定环境和运行时数据。编译器、源码及编译得到的 `loglens` 位于镜像中；每次变化的输入日志通过只读 bind mount 提供，输出报告通过可写 bind mount 返回宿主机。因此，更换输入日志时可以复用同一个镜像，不需要重新构建。

只发送 Conda 环境不能完整表达这份交付契约。Conda 可以管理部分编译器、软件包和依赖，但仍可能依赖宿主机操作系统、系统库以及额外的编译和启动说明。它也不会自动规定容器入口、输入文件的只读权限和输出文件的持久化方式，因此不同成员仍可能得到不同的运行环境或操作方式。

完整虚拟机也能提供隔离和可复现环境，但需要携带完整的客户操作系统，通常具有更大的磁盘体积、更高的内存占用和更慢的启动速度，分发与更新成本也更高。对于一个短时间运行的命令行日志分析工具，这些成本没有必要。Docker 在满足环境一致性和数据隔离要求的同时更加轻量。

### 1.3 可观察验收条件

写出至少四条可通过退出状态、输出、文件、镜像 ID 或镜像内容验证的条件。

1. 执行 `bash scripts/build.sh` 应返回退出状态 `0`，并且 `docker image inspect eesast-hw2026-loglens` 能查询到构建得到的镜像。
2. 执行 `docker run --rm eesast-hw2026-loglens --version` 应返回退出状态 `0`，标准输出的最后一行为 `loglens 1.0`。
3. 分析 `fixtures/team-alpha.log` 和带空格的 `fixtures/team beta.log` 后，宿主机指定位置应生成报告文件，文件内容应分别与题目给出的统计结果完全一致；容器结束后报告仍然存在。
4. 分析前后计算两份输入日志的哈希值，结果应保持不变，以证明只读 bind mount 阻止了容器修改宿主机输入。
5. 在两次分析前后分别使用 `docker image inspect` 记录 `eesast-hw2026-loglens` 的镜像 ID，两个 ID 应完全相同，以证明更换日志时复用了同一镜像，没有重新构建。
6. 对不存在的输入文件执行 `scripts/analyze.sh` 时，脚本应返回非零状态且不生成报告；检查镜像文件系统时也不应发现 `fixtures/` 中的运行时日志。

## 2. 镜像构建

### 2.1 构建上下文

build context 是什么？Dockerfile 在哪里？`COPY` 的源路径由什么决定？`.dockerignore` 排除了哪些内容，为什么？

本项目以仓库根目录作为 build context，以 `docker/Dockerfile` 作为 Dockerfile。`docker build` 的最后一个参数是 `"$ROOT_DIR"`，因此 `COPY src/loglens.cpp ./loglens.cpp` 的源路径由仓库根目录决定，而不是由 Dockerfile 所在的 `docker/` 目录决定；复制后的目标是镜像工作目录中的 `/build/loglens.cpp`。

`.dockerignore` 排除了 `.git`、`fixtures/`、`reports/`、`audit/`、`tests/`、`scripts/`、说明与报告文件以及 `.env` 类文件。这些内容不是编译 `loglens.cpp` 所需的输入，其中日志和报告属于运行时数据，Git 与环境变量文件还可能包含体积较大或敏感的信息。Dockerfile 没有使用宽泛的 `COPY . .`，只声明真正需要的源码文件。

### 2.2 构建期与运行期

哪些动作发生在构建期，哪些发生在每次容器运行时？为什么分析新日志不需要重新构建？

构建期由 `scripts/build.sh` 触发，包括读取固定的 `gcc:14-bookworm` 基础镜像、设置 `/build` 工作目录、复制 `src/loglens.cpp`、使用镜像内的 `g++` 编译 `/usr/local/bin/loglens`，以及把该程序设置为 exec-form `ENTRYPOINT`。这些步骤生成固定的镜像 `eesast-hw2026-loglens`。

运行期由 `scripts/analyze.sh` 触发，包括检查参数和输入文件、解析宿主机绝对路径、创建报告目录、只读挂载单个输入文件、可写挂载报告目录，以及启动临时容器执行已经编译好的 `loglens`。新日志只改变 bind mount 指向的宿主机文件，不改变编译器、源码或可执行程序，所以不需要重新构建镜像。

### 2.3 镜像证据

记录镜像构建结果、`--version` 输出，并说明如何确认运行时日志和报告没有被写入镜像。

`bash scripts/build.sh` 成功生成了镜像。`docker image inspect` 记录到镜像 ID 为 `sha256:e33fdf74714d8c175e34a3516ac3fd625170dead3ad82bdce6193c0b0317cfc5`，创建时间为 `2026-08-15T16:27:24.34247333Z`，镜像大小为 `1423132784` 字节。执行 `docker run --rm eesast-hw2026-loglens --version` 返回 `loglens 1.0`，退出状态为 `0`。

Dockerfile 只复制 `src/loglens.cpp`，且 `.dockerignore` 排除了 `fixtures/` 和 `reports/`。进一步在镜像中使用 `find` 搜索 `team-alpha.log` 与 `team beta.log`，命令以状态 `0` 确认两者均不存在，因此运行时日志和生成的报告没有被写入镜像。

## 3. 运行时数据流

### 3.1 数据流

用文字或图说明：宿主机输入文件、只读挂载点、容器进程、可写输出目录和宿主机报告之间的关系。

运行时数据流如下：

```text
宿主机输入文件
  -- 单文件、只读 bind mount --> 容器 /data/input.log
  --> 镜像内 /usr/local/bin/loglens
  --> 容器 /reports/<报告文件名>
  -- 目录、可写 bind mount --> 宿主机报告文件
```

`scripts/analyze.sh` 先把输入文件和报告目录转换为绝对路径。输入只映射到固定的 `/data/input.log` 并声明 `readonly`；报告目录映射到 `/reports`，程序在其中创建用户指定名称的文件。容器使用 `--rm` 删除时，两个 bind mount 指向的宿主机文件仍然存在。

### 3.2 不变量

给出证据说明：输入未修改、报告在容器删除后仍存在、两份日志使用同一镜像处理、带空格路径可以工作。

分析前后，`fixtures/team-alpha.log` 的 SHA-256 均为 `8fbbbf4590aa737387d9686473d4b6655f26275808ea0e302ec67d13af2871db`，`fixtures/team beta.log` 的 SHA-256 均为 `29dffe94cf8346f244411b645b118796b900b59bb53f4e6c021593335208dd2b`，证明输入没有被修改。

`reports/alpha.txt` 在容器删除后仍存在，内容为 `total=6`、`info=2`、`warning=2`、`error=2`、`other=0`。使用带空格的输入 `fixtures/team beta.log` 和输出 `reports/beta report.txt` 也成功，第二份报告为 `total=5`、`info=1`、`warning=1`、`error=1`、`other=2`。两次分析后的镜像 ID 均保持为 `sha256:e33fdf74714d8c175e34a3516ac3fd625170dead3ad82bdce6193c0b0317cfc5`，证明复用了同一镜像。按该镜像筛选 `docker ps -a` 没有结果，证明 `--rm` 没有留下停止容器。

### 3.3 失败行为

输入不存在、报告目录不可写或参数不足时分别应发生什么？至少实际验证其中两项。

参数不足时，脚本输出用法说明并返回状态 `2`；该行为已通过不带参数执行 `bash scripts/analyze.sh` 验证。输入不存在时，脚本输出 `Input file does not exist` 并返回状态 `2`；实际使用 `fixtures/not-found.log` 验证后，`reports/missing-input-should-not-exist.txt` 不存在。报告目录不可创建或不可写时，`mkdir -p` 或容器内程序会失败，并在 `set -euo pipefail` 的作用下使脚本返回非零状态。

## 4. 可复现性结论

另一位同学只获得仓库时，应按什么顺序重建和验证？列出仍依赖宿主机的条件，以及 Docker 不能替你固定的外部因素。

另一位同学只获得仓库后，应在仓库根目录依次执行：

```bash
bash scripts/build.sh
docker run --rm eesast-hw2026-loglens --version
bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt
bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"
bash tests/verify.sh
```

仍然依赖宿主机具备可运行 Linux 容器的 Docker Desktop 或 Docker Engine、可用的 Bash、足够的磁盘空间、对输入和报告目录的访问权限，以及首次构建时访问镜像仓库并拉取 `gcc:14-bookworm` 的网络条件。Docker 固定了镜像内用户空间和程序接口，但不能固定宿主机 CPU 架构、Docker 实现与版本、文件系统权限、网络可用性，也不能阻止远端标签将来更新；需要更严格的逐位复现时还应记录并固定基础镜像 digest。

## 5. 可选挑战

未完成可留空。若完成，说明它改变了什么边界、如何验证，以及是否引入新的平台假设。
