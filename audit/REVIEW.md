# AI 方案审查（audit/REVIEW.md）

审查对象：`audit/proposal/Dockerfile` 与 `audit/proposal/run.sh`。逐项按「观察 → 假设 → 风险/失败阶段 → 修改 → 验证证据」给出结论。

---

## 1. 基础镜像版本不稳定：`gcc:latest`

- **观察到的设计**：`FROM gcc:latest`。
- **依赖的假设**：未来拉取的 gcc 镜像永远包含兼容的 g++ 与 libstdc++。
- **风险/失败阶段**：任何人任何时候重新 build 都可能拉到新大版本（如 gcc 15/16），编译行为、ABI 或基础库变化导致**构建期**失败，或更隐蔽的**运行期**行为差异；同一个 `latest` 在不同机器上内容不同，破坏可复现性。
- **我的修改**：固定为任务要求的 `gcc:14-bookworm`（版本 + Debian 代号双重锁定）。
- **验证证据**：本仓库 `docker/Dockerfile` 使用 `gcc:14-bookworm`；`docker image inspect` 记录的镜像在两台机器上摘要一致；`tests/verify.sh` 的「基础镜像标签符合约定」检查通过。

## 2. 宽泛 COPY 把运行时数据与固定环境混进镜像

- **观察到的设计**：`COPY . .` 把整个构建上下文（含 `fixtures/`、`audit/`、`tests/`、`.git/`）复制进镜像。
- **依赖的假设**：构建上下文里只有编译需要的文件。
- **风险/失败阶段**：
  1. **构建期**——违反最小输入原则，`.git` 历史与测试数据全部进入镜像层，镜像膨胀且可能泄漏信息；
  2. **契约层面**——「待分析日志属于运行时输入，不应进入镜像」被直接破坏：fixtures 被固化进镜像，换日志就要重新 build；
  3. 删除后续层文件并不能消除早期层占用（分层只读）。
- **我的修改**：只 `COPY src/loglens.cpp`，并添加 `.dockerignore` 排除 fixtures/reports/audit/tests/.git/.env 等。
- **验证证据**：`docker history eesast-hw2026-loglens` 显示仅一层 COPY（src/loglens.cpp，~2KB）；verify.sh「未使用宽泛 COPY/ADD」「.dockerignore 覆盖」与「运行时数据被排除在镜像之外」检查通过。

## 3. exec form 写法错误：程序名与参数未拆分

- **观察到的设计**：`CMD ["./loglens /data/input.log /data/report.txt"]`——把整条命令当成**一个字符串**放在 JSON 数组里。
- **依赖的假设**：容器运行时会像 shell 一样把字符串按空格拆分。
- **风险/失败阶段**：**运行期立刻失败**。exec form 不经 shell 解析，内核会尝试执行名为 `./loglens /data/input.log /data/report.txt`（含空格的单个路径）的文件 → `no such file or directory`。且 `WORKDIR` 是 `/app` 而编译产物在 `/app/loglens`，相对路径 `./loglens` 依赖工作目录恰好正确，脆弱。
- **我的修改**：`ENTRYPOINT ["/usr/local/bin/loglens"]`（exec form，绝对路径，编译产物装到 PATH），参数由 `docker run` 尾部传入。
- **验证证据**：`docker run --rm eesast-hw2026-loglens --version` 输出 `loglens 1.0`；传入两个路径参数即完成分析——同一镜像两种用法均成功，证明参数被正确拆分传递。

## 4. 输入挂载非只读 + 整个仓库读写暴露

- **观察到的设计**：`docker run -v $PWD:/data loglens`——把当前目录（整个仓库根）以**读写**方式挂进容器。
- **依赖的假设**：容器内程序不会写挂载目录；仓库里没有需要保护的文件。
- **风险/失败阶段**：**运行期**。容器对整个仓库有写权限：分析程序 bug、误操作或被入侵的镜像可以直接改写源码/测试数据/`.git`；「输入日志只读，容器不得修改」的契约没有任何机制保障。另外挂载点与 CMD 里的 `/data/input.log`、`/data/report.txt` 路径对不上（挂的是仓库根，程序却找 `/data/input.log`），方案本身自相矛盾。
- **我的修改**：输入文件单独挂载为 `/data/input/input.log:ro`（`:ro` 只读）；报告目录单独挂载为可写 `/data/output`。最小权限：容器只能读那一份日志、只能写报告目录。
- **验证证据**：verify.sh 对 fixtures 两份日志做前后 sha256 对比「输入日志保持不变」通过；「分析脚本声明只读输入」静态检查通过。

## 5. 路径含空格时错误处理

- **观察到的设计**：`-v $PWD:/data` 未加引号。
- **依赖的假设**：仓库路径永远不含空格。
- **风险/失败阶段**：**运行期**。`$PWD` 展开含空格（如 `/home/user/team beta/`）时被 word splitting 拆碎，`-v` 收到残缺参数，docker 报 `invalid mount config` 或挂错目录。
- **我的修改**：analyze.sh 全程双引号包裹变量（`"$INPUT_ABS"`、`"$REPORT_DIR_ABS"` 等），且 `set -euo pipefail` 让任何未定义变量/失败立即终止。
- **验证证据**：`bash scripts/analyze.sh "fixtures/team beta.log" "reports/beta report.txt"` 成功，输入输出路径都含空格；verify.sh「处理带空格的输入与输出路径」通过。

## 6. 成功/失败发生在哪个阶段（总结）

| # | 问题 | 阶段 |
|---|---|---|
| 1 | `gcc:latest` 不锁定 | 构建期（将来某天突然坏） |
| 2 | `COPY . .` 混入运行时数据 | 构建期（契约破坏，镜像污染） |
| 3 | exec form 未拆参数 + 相对路径 | 运行期（立刻失败） |
| 4 | 读写整仓挂载 + 路径对不上 | 运行期（安全隐患 + 逻辑矛盾） |
| 5 | 未加引号的挂载变量 | 运行期（空格路径下失败） |

**结论：拒绝该方案原样使用**。其中 #3、#4 属于「跑都跑不起来/跑起来也不对」的硬伤；#1、#2、#5 属于契约与健壮性缺陷。修改后的实现（本仓库 docker/ + scripts/）已在保留原意图（同一镜像 + 挂载数据）的前提下全部修复，`tests/verify.sh` 全部通过。
