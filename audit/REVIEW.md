# AI 方案审查

## 1. 方案建立的对象模型

| 对象 | proposal 中的位置 | 边界问题 |
| --- | --- | --- |
| 编译器 | `FROM gcc:latest` 基础镜像 | 浮动标签，不可复现 |
| `loglens.cpp` 与源码 | `COPY . .` 把整个仓库复制进镜像 | 固定程序与运行时数据（fixtures）混在同一层 |
| 输入日志 | 运行时 `-v $PWD:/data`，把整个仓库根以可写方式挂载 | 无只读边界、目录级过度暴露 |
| 输出报告 | 期望程序写 `/data/report.txt`（即仓库根下的 report.txt） | 路径与真实输入不匹配，报告会污染仓库根 |

## 2. 逐项审查

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| 基础镜像标签 | `gcc:latest` | latest 在不同时间代表同一内容 | 构建期：每次拉取可能得到不同编译器，镜像不可复现 | 固定为 `gcc:14-bookworm` | 干净环境重复构建，`docker image inspect` 的 ID 一致 |
| build context 与 `COPY` | context 为仓库根，`COPY . .` | 整个仓库都适合进入镜像 | 构建期：`.git/ fixtures/ audit/ tests/` 全被固化进镜像，日志违反“不进镜像”契约 | 只 `COPY src/loglens.cpp`，并新增 `.dockerignore` | 构建上下文仅 26.11 kB；镜像内 `find /` 找不到 fixtures 日志 |
| 固定程序与运行时数据 | 程序随 COPY 进镜像，运行时又挂整个仓库 | 容器能同时“拥有”两份相同数据 | 同一份 fixtures 在镜像与宿主机各一份，数据归属混乱 | 程序只存在于镜像；输入日志运行期单文件只读挂载 | 换日志复用同一镜像（镜像 ID 不变）；输入 hash 前后一致 |
| `CMD` 的 exec form | `CMD ["./loglens /data/input.log /data/report.txt"]` 是单元素数组 | Docker 会像 shell 一样把字符串拆成命令+参数 | 运行期：Docker 把整串当可执行文件名 → `exec: no such file`；且 `CMD` 会被 `docker run` 后参数整体覆盖 | 改为 `ENTRYPOINT ["/app/loglens"]`，参数在 `docker run` 末尾追加 | `--version` 与两次 analyze 均成功 |
| 输入挂载权限 | `-v $PWD:/data` 未声明只读 | 容器不会改写宿主机文件 | 运行期：输入日志、源码都可能被容器覆盖 | 输入文件单独 `:ro` 挂载 | analyze 前后 `sha256sum` 一致（verify 通过） |
| 宿主机暴露范围 | 整个仓库根以 rw 挂到 `/data` | `/data/input.log` 这个路径存在 | 运行期：输入实际位于 `fixtures/team-alpha.log`，程序必然“Cannot open input”；仓库根还有被污染的风险 | 只挂载输入文件 + 只挂载报告所在目录 | 两份 fixture 均产出正确报告 |
| 路径引用 | `$PWD` 未加引号、未绝对化 | 仓库路径不含空格 | 运行期：含空格路径被拆成多个参数 | 双引号包裹 + `cd $(dirname …) && pwd` 转绝对路径 | verify 的带空格输入/输出路径用例通过 |

## 3. 阶段顺序

直接执行 `audit/proposal/run.sh`：

1. **构建期成功**：build context 是仓库根，`COPY . .` 能访问到 `src/loglens.cpp`，`RUN g++` 可以编译通过（但镜像里混入了 fixtures 等无关内容）。
2. **运行期第一个失败**：`CMD` 的 exec form 只有单个字符串元素，Docker 不会拆词，容器启动时报 `exec: "./loglens /data/input.log /data/report.txt": no such file or directory`，主进程从未真正运行。
3. **假设把它改成 shell form 让程序能启动**，第二个失败仍在运行期：程序去读 `/data/input.log`，但该文件在仓库根下并不存在（真实路径是 `fixtures/team-alpha.log`），`Cannot open input`，返回非零。
4. **即使给出正确输入路径**，输入以 rw 方式随整个仓库挂载，容器拥有修改源码与日志的能力，契约边界仍然被破坏。

## 4. 最终判断

- **可以保留的设计**：“在镜像内完成编译”“把程序作为容器主进程”的大方向正确，应继续采用。
- **必须修改的设计**：固定基础镜像标签；`COPY` 收窄到最小输入并配 `.dockerignore`；用 exec form 的 `ENTRYPOINT` 正确拆分程序与参数；运行时只读挂载单个输入文件、单独可写挂载报告目录；所有路径加引号并绝对化。
- **只属于优化的部分**：镜像瘦身（多阶段构建）、以非 root 用户运行、OCI 标注等。它们不改变正确性，属于可选加分项。

判断依据：每一处“必须修改”都对应交付契约中的一条（可复现、日志不进镜像、输入只读、报告回写、换日志不重建），并能用 `tests/verify.sh` 的可观察检查作为证据闭环。
