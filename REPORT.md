# LogLens 交付报告

> 姓名：梁皓云
>
> 班级：笃实51
>
> 操作系统与 CPU 架构：Windows 11（宿主机 windows/amd64）；容器运行于 linux/amd64
>
> Docker 版本：29.6.2（Client: windows/amd64，Server: linux/amd64）

## 1. 交付边界

### 1.1 数据与环境归属

完成下表。位置从镜像、容器可写层、bind mount、named volume 中选择；不使用的选项也要解释为什么不需要。

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像 | Docker 镜像 | 构建期 | 是 | 固定环境，构建期消费，随镜像分发复现 |
| `loglens.cpp` | 镜像 | Docker 镜像 | 构建期 | 是 | 构建期提供给编译器，脱离宿主机编译器 |
| `loglens` 可执行程序 | 镜像 | Docker 镜像 | 构建期 | 是 | 固定交付物，作为入口，运行期直接调用 |
| 输入日志 | bind mount | 宿主机 | 运行期 | 是 | 运行时输入随日志变化，不进镜像，只读满足契约 |
| 输出报告 | bind mount | 宿主机 | 运行期 | 是 | 报告由宿主机管理，容器结束仍存在 |

**不使用的位置：** 容器可写层临时且随 `--rm` 消失，放报告会丢，只承载单次运行的进程状态。named volume 由 Docker 管理在内部路径，宿主机不便查看；本场景运行时数据都是宿主机已有路径，bind mount 更贴切。

### 1.2 工具选择

为什么这项交付使用 Docker？只发送 Conda 环境或完整虚拟机分别会增加什么缺口或代价？

Conda 只管依赖包，管不了本任务的三件事：带 gcc 的固定编译环境、固定的可执行程序入口、运行时数据流契约。即便装了 g++，也无法表达构建期与运行期的阶段划分，无法强制输入只读，也无法作为整体分发复现；成员仍要在各自宿主机上手动装工具链。

完整虚拟机携带整套客户系统，体积大、启动慢、资源占用高，对"交付一个静态可执行程序"严重过度配置；从源码重建和版本控制远不如 Dockerfile 声明式可复现，也难把宿主机单个文件以只读方式精准挂入。

Docker 用 Dockerfile 把基础镜像、源码、编译命令固化为可重建镜像，固定环境与运行时输入在 `docker run` 时以 bind mount 分离，`--rm` 无残留，共享内核因而轻量。团队只需仓库加 Docker 即可复现。

### 1.3 可观察验收条件

写出至少四条可通过退出状态、输出、文件、镜像 ID 或镜像内容验证的条件。

1. `docker run --rm eesast-hw2026-loglens --version` 退出状态为 0 且唯一输出为 `loglens 1.0`。
2. 两次处理不同日志前后 `docker image inspect --format '{{.Id}}'` 得到的镜像 ID 相同，且 `analyze.sh` 中无 `docker build`。
3. 同一日志 analyze 前后 `sha256sum` 不变，证明输入只读、未被修改。
4. `--rm` 删除容器后宿主机 `reports/alpha.txt` 仍存在且内容为 `total=6 / info=2 / warning=2 / error=2 / other=0`。
5. 进入镜像 `find / -name team-alpha.log` 找不到 fixtures 日志，证明运行时输入未被打入镜像。
6. 路径含空格时 analyze 退出状态为 0 且报告内容符合预期；输入不存在时退出状态非零。

## 2. 镜像构建

### 2.1 构建上下文

build context 是什么？Dockerfile 在哪里？`COPY` 的源路径由什么决定？`.dockerignore` 排除了哪些内容，为什么？

build context 是仓库根目录 `EESAST-hw2026-docker/`，由 `scripts/build.sh` 中 `cd "$ROOT_DIR"` 后执行 `docker build -f docker/Dockerfile -t eesast-hw2026-loglens .` 确定：`-f` 指向 `docker/Dockerfile`，末尾的 `.` 把根目录作为 context 发送给守护进程。

Dockerfile 位于 `docker/Dockerfile`，与 context 分离；`COPY src/loglens.cpp src/loglens.cpp` 的源路径 `src/loglens.cpp` 是**相对 context 根目录**解析，而非相对 Dockerfile 所在目录，因此必须以根目录作为 context 才能正确命中源码。

`.dockerignore` 在 context 内排除：`.git`、`.gitignore`、`fixtures`、`reports`、`audit`、`tests`、`.env`、`.dockerignore`、`Dockerfile`、`docker`、`scripts`、`*.md`。排除理由：`fixtures`（运行时输入）、`reports`（运行时输出）、`audit`（审查材料）属于运行时或评分材料，不得进镜像；`.git`/`.env` 是版本库与机密数据；`scripts`、`*.md`、`Dockerfile`、`docker` 本身是构建脚本与文档，不是运行所需。这样 context 实际只剩 `src/loglens.cpp` 一个文件（`docker build` 日志显示 `transferring context: 60B`），既加速构建也守住"运行时数据不进镜像"的契约。

### 2.2 构建期与运行期

哪些动作发生在构建期，哪些发生在每次容器运行时？为什么分析新日志不需要重新构建？

**构建期（一次性，写入镜像层）：** `FROM gcc:14-bookworm` 提供工具链；`WORKDIR /app`；`COPY src/loglens.cpp src/loglens.cpp` 把源码装入镜像；`RUN g++ src/loglens.cpp -o /usr/local/bin/loglens` 用镜像内的 g++ 编译产出可执行程序；`ENTRYPOINT ["loglens"]` 固定入口。这一阶段把"编译器 + 源码 + 可执行程序"固化成不可变镜像。

**运行期（每次 `docker run`）：** 由 `scripts/analyze.sh` 以 bind mount 把宿主机的单份日志只读挂入、把报告目录可写挂入，容器内 `loglens` 进程读挂载点、写报告；`--rm` 让容器结束后可写层立即销毁。运行期不接触编译器，也不写镜像。

**为什么换日志不用重建：** 可执行程序 `loglens` 在构建期已经编好并随镜像分发；日志属于运行时输入，通过挂载点在 `docker run` 时注入，与镜像内容解耦。换日志只改变 `docker run` 的挂载参数，镜像 ID 不变，因此无需重新 `docker build`。

### 2.3 镜像证据

记录镜像构建结果、`--version` 输出，并说明如何确认运行时日志和报告没有被写入镜像。

- 镜像名：`eesast-hw2026-loglens:latest`
- 镜像 ID：`sha256:e1f6f2f4fd317d52bc951bfcad5a5450cc9a52962bbfecd3fecbc4b70080572b`（短 ID `e1f6f2f4fd31`），创建于 2026-08-07T07:26:37Z，架构 `linux/amd64`，压缩大小约 509 MB。
- 构建：`bash scripts/build.sh` 成功，`docker history` 显示在 `gcc:14-bookworm` 之上只新增 `WORKDIR /app` → `COPY src/loglens.cpp` → `RUN g++` → `ENTRYPOINT ["loglens"]` 四层，无任何 `COPY .`。
- `--version` 验证：`docker run --rm eesast-hw2026-loglens --version` 退出状态 0，唯一输出 `loglens 1.0`。

确认运行时数据未进镜像的证据（覆盖 ENTRYPOINT 后进入容器检查）：

- `/app` 下只有 `src/`，没有 `fixtures/`、没有 `reports/`（`ls` 返回 `No such file or directory`）。
- `find / -name team-alpha.log` 无结果；全镜像内只有 `/var/log/apt/*` 等基础镜像自带的系统日志，与任务输入无关。
- `COPY` 指令只声明了 `src/loglens.cpp`，context 经 `.dockerignore` 收窄到 60 字节，报告目录与日志在构建期根本不存在于 context 中，物理上无法进入镜像。

## 3. 运行时数据流

### 3.1 数据流

用文字或图说明：宿主机输入文件、只读挂载点、容器进程、可写输出目录和宿主机报告之间的关系。

```text
宿主机输入文件 (fixtures/team-alpha.log)
      │  只读 bind mount，单文件 (readonly)
      ▼
容器内 /loglens/input.log  ──▶  loglens 进程（镜像 ENTRYPOINT）
                                      │  写报告
                                      ▼
容器内 /loglens/out/<报告名>  ──可写 bind mount，目录──▶  宿主机报告 (reports/alpha.txt)
```

`analyze.sh` 把输入路径转绝对路径后，用 `--mount type=bind,source=<输入>,target=/loglens/input.log,readonly` 把**单个输入文件**以只读方式挂入容器（容器无法修改输入）；把报告所在目录用 `--mount type=bind,source=<报告目录>,target=/loglens/out` 以可写方式挂入，`loglens` 写到 `/loglens/out/<报告文件名>` 即直接落到宿主机报告路径。容器以 `--rm` 运行，进程结束后容器及其可写层立即销毁，只有挂载进来的宿主机文件和写出的报告保留。输入是单文件挂载、报告是目录挂载，二者严格分离。

### 3.2 不变量

给出证据说明：输入未修改、报告在容器删除后仍存在、两份日志使用同一镜像处理、带空格路径可以工作。

- **输入未修改**：处理前后 `sha256sum` 完全一致——`team-alpha.log` = `341d6b268aa4ce186e68993dc9c79d7c0a0f45c428f912c0fc26c1120914f279`，`team beta.log` = `443a1ea70ed5229cb72e84e1a166719c2268feaeca71927cf471d99dfc0b42e6`。输入以 `readonly` 挂载，容器在文件系统层面无法写入，证据与机制一致。
- **报告在容器删除后仍存在**：容器以 `--rm` 运行，结束后 `reports/alpha.txt` 仍在，内容为 `total=6 / info=2 / warning=2 / error=2 / other=0`；`reports/beta report.txt` 内容为 `total=5 / info=1 / warning=1 / error=1 / other=2`。报告写在可写挂载的宿主机目录，不随容器消失。
- **两份日志使用同一镜像**：`alpha` 与 `beta` 均由镜像 `eesast-hw2026-loglens`（ID `sha256:e1f6f2f4fd317d52bc951bfcad5a5450cc9a52962bbfecd3fecbc4b70080572b`）处理；`analyze.sh` 中不含任何镜像构建命令，连续两次分析前后镜像 ID 不变（已在 §3.3 之外单独验证）。
- **带空格路径可以工作**：输入 `fixtures/team beta.log`、输出 `reports/beta report.txt` 均含空格，`analyze.sh` 退出状态 0 且报告内容符合预期。脚本对路径全程加引号，并用绝对路径规避 bind mount 源必须是绝对路径的限制。

### 3.3 失败行为

输入不存在、报告目录不可写或参数不足时分别应发生什么？至少实际验证其中两项。

- **参数不足**：`bash scripts/analyze.sh only-one-arg`（参数数 ≠ 2）→ 打印 Usage，退出状态 2。（已实测）
- **输入不存在**：`bash scripts/analyze.sh fixtures/nonexistent.log reports/x.txt` → 在启动容器前被 `[[ ! -f ]]` 拦截，提示 `Input file does not exist`，退出状态 2，不创建报告文件。（已实测）
- **报告目录不可写**：若挂载的报告目录不可写，`loglens` 打不开输出文件，返回 4（`Cannot open output`），经 `set -e` 透传为脚本退出状态 4。该项由程序内逻辑保证，未单独构造只读目录实测。

三项均返回非零状态，满足"输入不存在、参数不足或程序失败时返回非零状态"的契约。

## 4. 可复现性结论

另一位同学只获得仓库时，应按什么顺序重建和验证？列出仍依赖宿主机的条件，以及 Docker 不能替你固定的外部因素。

**重建与验证顺序：**

1. 克隆仓库，确认本机已安装 Docker 并能拉取 `gcc:14-bookworm`；
2. `bash scripts/build.sh` 构建镜像 `eesast-hw2026-loglens`（构建期编译，宿主机无需 C++ 编译器）；
3. 用 `docker run --rm eesast-hw2026-loglens --version`（应输出 `loglens 1.0`）验证接口；用 `bash scripts/analyze.sh <输入> <报告>` 处理任意日志；
4. `bash tests/verify.sh` 跑自动验收。

**仍依赖宿主机的条件：**

- 已安装 Docker Desktop / Engine，当前用户有权限运行 `docker`；
- 能访问 Docker Hub 或镜像加速器，拉到基础镜像 `gcc:14-bookworm`（首次约 509 MB）；
- 宿主机存在待分析的输入日志，且报告输出目录可写（`analyze.sh` 会 `mkdir -p` 自动创建报告目录）。

**Docker 不能替你固定的外部因素：**

- 网络可达性与镜像加速器配置——决定能否拉到基础镜像，直连 Docker Hub 在部分地区会超时；
- 输入日志的内容——分析结果随输入而变，镜像只固定程序、不固定数据；
- 宿主机 CPU 架构——镜像按 `linux/amd64` 构建，在 `arm64` 等架构上需模拟或改选匹配的基础镜像。

## 5. 可选挑战

未完成可留空。若完成，说明它改变了什么边界、如何验证，以及是否引入新的平台假设。
