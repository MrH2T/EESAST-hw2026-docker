# AI 方案审查

审查对象：`audit/proposal/Dockerfile` 与 `audit/proposal/run.sh`。

## 1. 方案建立的对象模型

方案把几乎所有内容放进了镜像：

```text
镜像（gcc:latest，COPY . .）：
  编译器、源码、loglens 可执行程序、fixtures 日志、audit/tests/.git 等全部仓库内容

运行时：
  docker run -v $PWD:/data loglens
  把整个仓库根目录以读写方式挂到 /data，期望程序读写 /data/input.log 与 /data/report.txt
```

数据边界：固定环境（编译器/程序）与运行时输入（日志）没有分离；日志既被 COPY 进镜像，又被运行时以整个目录读写挂载的方式重复提供。

## 2. 逐项审查

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| 基础镜像标签 | `FROM gcc:latest` | `latest` 始终指向兼容版本且永不改变 | 构建期：不同时间构建可能得到不同工具链，无法可复现 | 固定为 `gcc:14-bookworm` | 构建使用 `FROM docker.io/library/gcc:14-bookworm@sha256:5e927c…`，`--version` 稳定输出 `loglens 1.0` |
| build context 与 `COPY` | `COPY . .` | 构建上下文包含整个仓库，且全部内容都应进镜像 | 构建期：fixtures 日志、审查材料、`.git` 被写入镜像，镜像膨胀且运行时数据失去"宿主机管理"边界 | 上下文固定为仓库根目录，只 `COPY src/loglens.cpp` | `.dockerignore` 生效（构建上下文仅约 100B/60B），`PASS 运行时输入未进入镜像` |
| 固定程序与运行时数据 | 日志既进镜像又被挂载 | 两处数据来源始终一致 | 运行期：修改宿主机日志不会反映到镜像内副本，数据归属混乱 | 日志只通过只读 bind mount 在运行时提供，不 COPY 进镜像 | 两次分析 `PASS 输入日志保持不变`，且未触发镜像重建（`PASS 两份输入复用同一镜像`） |
| `CMD` 的 exec form | `CMD ["./loglens /data/input.log /data/report.txt"]` | Docker 会把整串字符串拆成程序名和参数 | 运行期：exec form 不做 shell 拆分，整串被当作可执行文件名，容器启动即失败 | 使用 `ENTRYPOINT ["/usr/local/bin/loglens"]`，路径由 `docker run` 参数传入 | 修正后 `PASS 镜像版本接口`（输出 `loglens 1.0`） |
| 输入挂载权限 | `-v $PWD:/data` | 容器可信任且不会改动宿主机文件 | 运行期：整个仓库以读写方式暴露，输入文件可被意外修改 | 输入文件单独挂载并加 `:ro`，输出目录单独可写挂载 | `analyze.sh` 声明只读输入（`PASS 分析脚本声明只读输入`），两次分析后输入哈希不变 |
| 宿主机暴露范围 | 挂载整个 `$PWD` | 容器需要访问仓库全部内容 | 运行期：不必要的读写暴露面；空格路径下 `$PWD` 展开还可能导致挂载失败 | 只挂载输入文件与报告目录两个明确路径 | `analyze.sh` 仅含两个 `-v`（输入 `:ro`、输出目录），两次分析全部通过 |
| 路径引用 | run.sh 直接展开 `$PWD`，程序参数写死 `/data/input.log` | 仓库根目录下永远存在 `input.log`，路径无空格 | 运行期：实际输入在 `fixtures/` 且可能带空格，必然失败 | `analyze.sh` 接收两个参数，全部路径加引号并转为绝对路径 | `PASS 处理带空格的输入与输出路径`、`PASS beta 报告` |

## 3. 阶段顺序

直接执行 `audit/proposal/run.sh` 时，最先出现的失败在**运行期**：`CMD` 使用 exec form 但把"程序 + 参数"写成单个字符串，Docker 不会用 shell 拆分，容器会因找不到名为 `./loglens /data/input.log /data/report.txt` 的可执行文件而启动失败。

修复该问题后，下一层失败仍是运行期：仓库根目录并不存在 `input.log`（输入实际位于 `fixtures/`），`loglens` 打开 `/data/input.log` 失败并返回非零状态。

在此之前构建期已经埋下问题：`gcc:latest` 不固定、`COPY . .` 把运行时数据写入镜像。它们不立刻导致失败，但破坏可复现性与数据边界。

## 4. 最终判断

- 必须修改：基础镜像固定为 `gcc:14-bookworm`；`COPY` 收窄到 `src/loglens.cpp`；`CMD` 改为正确的 exec form 入口；输入只读、输出目录单独可写挂载；路径加引号。
- 可以保留：`WORKDIR /app` 的约定、以仓库根目录为 build context 的思路。
- 属于优化而非正确性要求：是否使用多阶段构建去掉编译器、是否使用非 root 用户、是否添加 OCI 标注。

依据：交付契约要求"固定环境进镜像、运行时输入来自宿主机、报告写回宿主机、可复现"。上述"必须修改"项每一条都直接对应契约或会在构建/运行期产生可观察失败。
