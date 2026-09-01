# LogLens 交付报告

> 姓名：孙中天
>
> 班级：无52
>
> 操作系统与 CPU 架构：Windows 11, x86_64
>
> Docker 版本：Docker version 29.7.2

## 1. 交付边界

### 1.1 数据与环境归属

完成下表。位置从镜像、容器可写层、bind mount、named volume 中选择；不使用的选项也要解释为什么不需要。

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像 | 镜像构建者 | 构建阶段（build） | 是 | 编译器属于固定环境，交付契约要求用镜像交付。构建时编译源码，构建完成后编译器始终存在于镜像中，不受容器生命周期影响 |
| `loglens.cpp` | 镜像 | 镜像构建者  | 构建阶段（build） | 是| 源码是编译的必要输入，在构建阶段通过 COPY 进入镜像并被编译。README 要求"不使用宿主机编译器"，因此源码必须进入镜像的构建环境。|
| `loglens` 可执行程序 | 镜像 | 镜像构建者 | 构建阶段（build） | 是 | 可执行程序是固定环境的组成部分，由构建阶段编译产生。它是容器启动时的默认入口（CMD），同一镜像可反复使用，无需随日志变化重新构建 |
| 输入日志 | bind mount（只读） | 宿主机用户 |运行阶段（run） | 是 | 日志是运行时输入，每次分析可能不同，不应进入镜像。通过只读 bind mount 在运行阶段提供，容器无法修改原始日志。|
| 输出报告 | bind mount（可写） | 宿主机用户 | 运行阶段（run） | 是 | 报告由宿主机管理，容器删除后仍需存在。通过可写 bind mount 将宿主机目录挂载到容器，程序写入的报告直接落在宿主机上，生命周期独立于容器 |

### 不用容器可写层和named volume的原因：
容器可写层：所有数据在容器删除后丢失，不满足"报告容器删除后仍存在"和"日志由宿主机管理"的要求。仅适合临时缓存，本交付场景不需要。

named volume：虽然删除容器后数据保留，但数据由 Docker 管理、不直接暴露在宿主机文件系统，用户不方便直接查看报告或替换日志。交付契约明确要求"宿主机管理"，因此 bind mount 更直接。
### 1.2 工具选择

为什么这项交付使用 Docker？只发送 Conda 环境或完整虚拟机分别会增加什么缺口或代价？

Conda 只有软件包版本，没有包括"程序怎么编译、怎么启动"。别人拿到 Conda 环境后，需要自行安装编译器、编译源码、设置启动命令，无法一键复现。同时 Conda 不隔离文件系统，存在出现环境变量、路径冲突等问题的风险。虚拟机占用空间较大，启动较慢，分发麻烦。而且虚拟机镜像里包含一整个 OS，对方拿到后还需要搭编译环境、编译程序，环境本身没有固化。
Dockerfile 把"装什么编译器、COPY 什么源码、怎么编译、怎么启动"这些方法全部写成文本，任何人 docker build && docker run 就能得到完全一致的结果。镜像占用空间小仅有几百 MB、启动迅速，能很好的满足交付契约。

### 1.3 可观察验收条件

写出至少四条可通过退出状态、输出、文件、镜像 ID 或镜像内容验证的条件。

1. **镜像构建成功**（退出码 + 镜像 ID）：`docker build` 退出码为 `0`，`docker images` 可见新生成的镜像 ID，证明 Dockerfile 全部指令正确执行、镜像已产出。
2. **程序正常启动并退出**（退出码）：`docker run` 的退出码为 `0`，证明 LogLens 在容器内成功运行并正常结束，未发生崩溃或异常退出。
3. **报告文件出现在宿主机**（文件存在性）：`docker run` 完成后，宿主机输出目录中出现非空的报告文件，证明 bind mount 可写挂载生效、程序输出正确写回宿主机。
4. **输入日志未被修改**（文件哈希）：对输入日志取运行前后的 `md5` 或 `sha256` 哈希值，两次结果一致，证明只读挂载生效、容器未修改原始日志。
5. **镜像不包含运行时数据**（镜像内容）：`docker run --rm --entrypoint ls <镜像名>` 查看镜像内文件，确认其中没有 `.log` 日志文件或 `.report` 报告文件，证明运行时数据没有意外写入镜像、数据边界正确。

## 2. 镜像构建

### 2.1 构建上下文

build context 是什么？Dockerfile 在哪里？`COPY` 的源路径由什么决定？`.dockerignore` 排除了哪些内容，为什么？
- **build context**：仓库根目录由 `docker build` 命令末尾的 `.` 指定。
- **Dockerfile 位置**：`docker/Dockerfile`，通过 `-f docker/Dockerfile` 显式指定。
- **COPY 源路径**：由构建上下文决定。`COPY src/loglens.cpp .` 中的 `src/loglens.cpp` 是相对于构建上下文（仓库根目录）的路径，因此构建器能访问到 `src/loglens.cpp`。
- **.dockerignore 排除内容**：`.git`（Git 数据）、`fixtures/`（运行时日志）、`reports/`（输出报告）、`audit/`（审查材料）、`tests/`（测试脚本）、`.env`（环境变量文件）、`*.md`（文档）。理由：这些内容不属于固定环境，不应进入镜像；排除后还能缩小构建上下文、加快构建速度。


### 2.2 构建期与运行期

哪些动作发生在构建期，哪些发生在每次容器运行时？为什么分析新日志不需要重新构建？

- 构建期的动作：`FROM` 拉取基础镜像，`WORKDIR` 设置工作目录，`COPY` 复制源码，`RUN g++` 编译生成可执行程序。这些动作在 `docker build` 时一次性完成，结果写入镜像。
- 运行期的动作：`docker run` 创建容器，通过 bind mount 将宿主机日志和报告目录挂载进容器，容器内的 `loglens` 程序读取日志、写入报告。每次运行不修改镜像。
- 不需要重新构建的原因：因为 `loglens` 可执行程序已固化在镜像中，日志是运行时通过 bind mount 传入的运行时输入。更换日志文件只需重新 `docker run`，无需重新 `docker build`。


### 2.3 镜像证据

记录镜像构建结果、`--version` 输出，并说明如何确认运行时日志和报告没有被写入镜像。

- **结果**：`docker build` 成功完成，镜像 ID 为 `ae54bb1c8c20`，镜像名 `eesast-hw2026-loglens:latest`。
- **--version 输出**：`docker run --rm eesast-hw2026-loglens --version` 输出 `loglens 1.0`，退出码 `0`。
- **确认运行时数据未写入镜像**：运行 `docker run --rm --entrypoint find eesast-hw2026-loglens / -name "*.log" -o -name "*.txt"` 检查镜像内文件，确认镜像中不存在 `team-alpha.log`、`team beta.log` 等日志文件或报告文件。日志和报告仅通过 bind mount 在运行时提供，未进入镜像。


## 3. 运行时数据流

### 3.1 数据流

用文字或图说明：宿主机输入文件、只读挂载点、容器进程、可写输出目录和宿主机报告之间的关系。

数据流如下：

1. **宿主机输入文件**（如 `fixtures/team-alpha.log`）通过只读 bind mount（`:ro`）挂载到容器内 `/data/` 目录。
2. **宿主机输出目录**（如 `reports/`）通过可写 bind mount 挂载到容器内 `/out/` 目录。
3. 容器内的 `loglens` 进程从 `/data/` 读取日志，经过分析后，将报告写入 `/out/`。
4. 容器退出后（`--rm` 自动删除），报告文件已写入宿主机 `reports/` 目录，输入日志原样保留在宿主机。

简图：宿主机日志 → 只读挂载 → 容器内 `/data/` → `loglens` 进程 → 容器内 `/out/` → 可写挂载 → 宿主机 `reports/` 目录

### 3.2 不变量

给出证据说明：输入未修改、报告在容器删除后仍存在、两份日志使用同一镜像处理、带空格路径可以工作。

- **输入未修改**：运行前后对 `team-alpha.log` 和 `team beta.log` 取 SHA256 哈希值，运行前后一致。
- **报告在容器删除后仍存在**：`docker run --rm` 删除容器后，`reports/alpha.txt` 和 `reports/beta report.txt` 仍在宿主机上，内容完整。
- **两份日志使用同一镜像处理**：两次分析前后 `docker images` 显示的镜像 ID 均为 `ae54bb1c8c20`，未发生变化。
- **带空格路径可以工作**：输入 `fixtures/team beta.log` 和输出 `reports/beta report.txt` 均含空格，分析正常完成，报告内容正确。


### 3.3 失败行为

输入不存在、报告目录不可写或参数不足时分别应发生什么？至少实际验证其中两项。

- **输入不存在**：`bash scripts/analyze.sh fixtures/not-found.log reports/should-not-exist.txt` 返回非零退出码（脚本中的文件存在检查生效）。
- **报告目录不可写**：将报告路径指向一个不可写位置时，`loglens` 无法打开输出文件，返回退出码 `4`。
- **参数不足**：`bash scripts/analyze.sh` 缺参数时，脚本输出 `Usage` 提示并返回退出码 `2`。


## 4. 可复现性结论

另一位同学只获得仓库时，应按什么顺序重建和验证？列出仍依赖宿主机的条件，以及 Docker 不能替你固定的外部因素。

另一位同学只需按以下顺序即可重建并验证：

1. `git clone` 仓库到本地；
2. 确保安装了 Docker Desktop 或 Docker Engine；
3. `bash scripts/build.sh` 构建镜像；
4. `docker run --rm eesast-hw2026-loglens --version` 验证镜像接口；
5. `bash scripts/analyze.sh fixtures/team-alpha.log reports/alpha.txt` 处理第一份日志；
6. `bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"` 处理含空格的第二份日志；
7. `bash tests/verify.sh` 运行自动验收。

**仍依赖宿主机的条件**：
- 需要 Docker 运行环境（Docker Desktop 或 Docker Engine）；
- 需要 Linux 容器支持（Windows/macOS 上需 Docker Desktop 提供的 Linux VM）；
- 需要网络连接以拉取基础镜像 `gcc:14-bookworm`；
- 宿主机 CPU 架构需与镜像兼容（x86_64）。

**Docker 不能固定的外部因素**：
- 宿主机内核版本和功能；
- CPU 架构（镜像为 x86_64，无法在 ARM 上直接运行）；
- 基础镜像的可用性（依赖 Docker Hub 或镜像加速器）；
- 文件系统权限（bind mount 的权限受宿主机文件系统控制）。

## 5. 可选挑战

未完成可留空。若完成，说明它改变了什么边界、如何验证，以及是否引入新的平台假设。
