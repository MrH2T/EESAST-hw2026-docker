# AI 方案审查

不要只写“错误”或给出修复后的命令。每项结论都要包含设计、假设、风险或失败阶段、修改和证据。

## 1. 方案建立的对象模型

用一张表或一段数据流说明该方案把程序、编译器、输入日志和报告分别放在何处。

该方案的对象归属（按 `audit/proposal/Dockerfile` 与 `run.sh` 推断）：

| 对象 | proposal 放置位置 | 进入阶段 | 问题 |
| --- | --- | --- | --- |
| 编译器（gcc） | 镜像（`FROM gcc:latest`） | 构建期 | 标签浮动，版本不可复现 |
| 源码 `loglens.cpp` | 镜像（`COPY . .` 拷入 `/app`） | 构建期 | 与运行时数据一并整目录拷入 |
| 可执行程序 `loglens` | 镜像（`RUN g++` 产出到 `/app/loglens`） | 构建期 | 路径合理，但被错误的 `CMD` 引用 |
| 输入日志 | 既在镜像（`COPY . .` 会带入 `fixtures/`）又在挂载（`/data`） | 构建+运行 | 固定程序与运行时数据混淆 |
| 输出报告 | 挂载目录 `/data` 内（容器写 `/data/report.txt`） | 运行期 | 整个仓库被读写挂载，无最小权限 |

数据流：`docker build` 把仓库根整体拷入镜像 → `docker run -v $PWD:/data` 又把整个仓库读写挂回容器 → `CMD` 尝试运行 `./loglens /data/input.log /data/report.txt`。固定程序（源码/可执行程序）与运行时数据（日志/报告）既进了镜像又走了挂载，职责重叠且权限失控。

## 2. 逐项审查

至少审查以下方面：

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| 基础镜像标签 | `FROM gcc:latest` | latest 稳定 | tag 浮动、不可复现；构建期 | `gcc:14-bookworm` | 我镜像 `docker history` 为 14-bookworm，verify 通过 |
| build context 与 `COPY` | `COPY . .` | context 干净 | 无 `.dockerignore` 会打入 fixtures/.git/.env；构建期 | 仅 `COPY src/loglens.cpp` + `.dockerignore` | 复刻 context 收窄到 1.69 kB；我镜像 context 60 B |
| 固定程序与运行时数据 | `COPY .` 拷全部又挂 `/data` 读 | 数据可同时进镜像 | 违反"运行时数据不进镜像"、镜像膨胀 | 镜像只含程序，数据走 mount | 我镜像内 `find` 无 fixtures |
| `CMD` exec form | `["./loglens /data/input.log /data/report.txt"]` | 数组字符串会被 shell 拆参 | exec form 不经 shell，整串当文件名；运行期启动失败 | `ENTRYPOINT ["loglens"]` + run 传参 | 复刻报 `stat ...: no such file`，exit 127 |
| 输入挂载权限 | `-v $PWD:/data` 默认 rw | 容器可写工作目录 | 违反"输入只读"；运行期 | 单文件 `--mount readonly` | 我方案 sha256 处理前后一致 |
| 宿主机暴露范围 | `-v $PWD:/data` 挂全仓库 | 容器需要整目录 | 整仓库读写暴露；运行期 | 只挂输入文件 + 报告目录 | 我方案不暴露源码/.git |
| 路径引用 | `$PWD` 未引号；硬编码 `/data/input.log` | 无空格、输入叫 input.log | 空格被切分、文件名不符；运行期 | 全程引号 + 文件名作参数 | 复刻 exit 3；我方案空格路径成功 |

## 3. 阶段顺序

如果直接执行 `audit/proposal/run.sh`，最先出现的失败是什么？修复它之后还会出现什么？按构建期和运行期说明顺序。

**构建期**（`docker build`）：`FROM gcc:latest` 网络通则成功，但 tag 浮动；`COPY . .` 语法成功（当前仓库因根 `.dockerignore` 只拷 `src`，proposal 自身不保证）；`RUN g++` 成功。构建"看似成功"，但已埋下版本浮动与 context 污染隐患。

**运行期**（`docker run -v $PWD:/data loglens`）失败链（实测）：

1. **最先失败——CMD exec form 单元素**：docker 把整串当可执行文件路径，报 `exec: "./loglens /data/input.log /data/report.txt": stat ...: no such file or directory`，**exit 127**，容器启动即退。
2. 修复 CMD 拆分后——**输入缺失**：`/data/input.log` 不存在（实际是 `fixtures/team-alpha.log`），loglens 报 `Cannot open input`，**exit 3**。
3. 再修正输入名后——**挂载权限/路径**：`-v $PWD:/data` 仍读写挂载整个仓库（违反只读），且 `$PWD` 未引号在含空格路径时被切分。

## 4. 最终判断

哪些设计可以保留，哪些必须修改，哪些只是优化而不是正确性要求？说明判断依据。

- **必须修改（正确性，违反契约即失败）**：基础镜像固定为 `gcc:14-bookworm`；`COPY .` 收窄为最小 COPY + `.dockerignore`；CMD exec form 正确拆分（否则容器 exit 127 起不来）；输入只读挂载；不读写挂载整个仓库；路径加引号；运行脚本不 `docker build`（换日志复用同一镜像）。判断依据：这些直接违反"固定环境进镜像、运行时数据走挂载、输入只读、换数据不重建"的硬契约。
- **可以保留（思路正确，只需收紧）**：`WORKDIR /app`、`RUN g++ src/loglens.cpp` 编译、用 bind mount 传递数据——方向对，问题只在版本固定、COPY 范围与挂载权限。
- **优化而非正确性（影响验收整洁度但不致命）**：镜像名 `loglens` → 约定的 `eesast-hw2026-loglens`；补 `--rm`；补参数校验与非零退出码。
