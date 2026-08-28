# AI 方案审查

不要只写“错误”或给出修复后的命令。每项结论都要包含设计、假设、风险或失败阶段、修改和证据。

## 1. 方案建立的对象模型

用一张表或一段数据流说明该方案把程序、编译器、输入日志和报告分别放在何处。
| 审查项目 | 观察到的设计 | 它依赖的假设 | 风险或失败阶段 | 我的修改 | 可观察的验证证据 |
| --- | --- | --- | --- | --- | --- |
| **基础镜像版本是否稳定** | `FROM gcc:latest` | `latest` 始终指向稳定而且向前兼容的版本 | **构建期/运行期**：`latest` 标签可能不固定，会拉取到别的版本 | 基础镜像版本定格为 `FROM gcc:14-bookworm` | 多次构建时拉取的摘要（Digest）不变 |
| **COPY 的范围与 build context** | `COPY . .` | 当前工作目录之下所有文件都是镜像构建必需的源码 | **构建期**：无差别将整个仓库复制进镜像，造成构建上下文极大，破坏缓存且造成动态数据泄露 | 配置 `.dockerignore` 排除无关目录，`Dockerfile` 中仅复制源码 `COPY src/loglens.cpp .` | 运行 `docker history eesast-hw2026-loglens`，确认 `COPY` 指令所在层的大小仅为源码文件大小（几 KB），不包含 `fixtures/` 或 `reports/` 目录 |
| **固定程序和运行时数据是否混在一起** | 通过 `COPY . .` 将日志和报告目录拷入镜像，并在 `CMD` 中硬编码固定路径 `/data/input.log` 与 `/data/report.txt` | 待分析的数据文件名和路径都是永久不变的 | **运行期/交付期**：违背“固定程序进镜像、动态数据靠挂载”原则，处理不同日志时无法复用同一个镜像 | 镜像只保留编译生成的 `loglens` 程序，配置 `ENTRYPOINT ["/app/loglens"]`；运行时日志与报告通过外部 Bind Mount 挂载并由参数传递 | 连续分析两份不同的日志文件（如 `team-alpha.log` 与 `team beta.log`），不需要重新执行 `docker build`，且运行 `docker inspect` 观察到的镜像 ID 保持不变 |
| **exec form 是否把程序名和参数正确拆分** | `CMD ["./loglens /data/input.log /data/report.txt"]` | JSON 数组中的单个字符串元素会被自动按空格拆分 | **运行期**：Linux 系统调用直接将整串带空格的文本误当成可执行文件名，导致找不到程序崩溃 | 采用正确拆分的 exec form 数组设置入口：`ENTRYPOINT ["/app/loglens"]`，具体参数在 `docker run` 启动时作为后续参数传入 | `docker run --rm eesast-hw2026-loglens --version` 能正常输出 `loglens 1.0` 且返回退出码 `0`，不会抛出 `executable file not found` 错误 |
| **输入挂载是否只读** | `docker run -v $PWD:/data loglens` | 假设容器内部进程永远是安全的，绝不会误删或修改源数据 | **运行期**：未配置 `:ro` 标记，默认挂载为读写（RW）模式。若容器内代码存在逻辑 Bug 或被恶意破坏，宿主机原始日志有被修改或删除的风险 | 单独挂载输入日志文件，并显示指定只读权限 `:ro`（如 `-v "$ABS_INPUT":/input.log:ro`） | 在容器内尝试写入该文件（如 `echo "test" > /input.log`）会触发 `Read-only file system` 报错；分析前后宿主机原始日志文件的 MD5 哈希值完全一致 |
| **是否把整个仓库以读写方式暴露给容器** | `docker run -v $PWD:/data loglens` | 假设容器内进程永远是安全的，直接映射整个工作目录没问题 | **运行期**：把源代码、构建脚本及 Git 元数据以读写方式暴露，破坏了安全隔离边界，可能出现意外的代码更改 | 实现精准挂载，输入日志文件单独只读挂载，输出报告所在目录单独可写挂载（`-v "$ABS_REPORT_DIR":/output_dir`） | 检查 `docker run` 命令参数，挂载点仅包含具体日志文件与报告输出目录，仓库根目录未出现在挂载路径中 |
| **路径中包含空格时是否仍然正确** | `run.sh` 中使用了未加双引号保护的环境变量 `-v $PWD:/data` | 宿主机项目路径及后续参数路径中绝对不含有任何空格 | **运行期**：若项目存储在包含空格的目录，Bash 展开变量时会按空格切碎路径为多个参数，导致 `docker run` 报语法错误而拒绝运行 | 脚本中所有涉及路径和环境变量的地方均使用双引号包裹，如 `"$PWD"`、`"$ABS_INPUT"`、`"$ABS_REPORT_DIR"` | 在包含空格的路径下（如 `"fixtures/team beta.log"` 与 `"reports/beta report.txt"`）运行脚本，能够正常解析并成功生成分析报告 |
| **方案的成功或失败发生在哪个阶段** | Dockerfile 与 run.sh 在 `docker build` 阶段可以表面上成功生成镜像，但在 `docker run` 运行时触发崩溃 | 假设只要 `docker build` 命令顺畅执行且无报错，就代表整个 Docker 交付方案完全正确 | **运行期**：由于 `CMD` 里的字符串拼接错误在构建阶段不会被语法检查捕捉，构建出来的镜像看似成功，但在运行容器主进程时会因找不到对应程序而报 127 或 126 错误退出 | 解耦构建与运行阶段，在 `scripts/build.sh` 中完成编译，在 `scripts/analyze.sh` 中通过正确的入口点启动容器，并使用自动化测试验证运行状态 | 运行 `bash tests/verify.sh` 时，容器在构建和运行两阶段均能返回状态码 `0` 并打印预期输出 |
## 2. 逐项审查

至少审查以下方面：

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| **基础镜像标签** | `FROM gcc:latest` | `latest` 标签始终指向稳定且向前兼容的版本 | **构建期/运行期**：`latest` 标签随上游隐式更新，可能拉取到不兼容的编译器版本，破坏构建可复现性 | 将基础镜像版本严格定格为 `FROM gcc:14-bookworm` | 检查 `docker/Dockerfile` 明确写为 `gcc:14-bookworm`，多次构建拉取的 Base Image Digest（摘要）锁定不变 |
| **build context 与 `COPY`** | `COPY . .` 且未配置 `.dockerignore` | 当前工作目录下所有文件均是镜像构建必需的源码 | **构建期**：无差别将整个仓库（包括 `fixtures/`、`reports/` 等）复制进镜像，造成构建上下文极大，破坏缓存且泄露动态数据 | 配置 `.dockerignore` 排除无关文件；在 Dockerfile 中仅复制源码 `COPY src/loglens.cpp .` | 运行 `docker history eesast-hw2026-loglens`，确认 `COPY` 层仅 KB 级别，不包含 `fixtures/` 或 `reports/` 目录 |
| **固定程序与运行时数据** | 将日志和报告文件拷入镜像，并在 `CMD` 中硬编码固定路径 `/data/input.log` | 待分析的数据文件名与路径是永久固定不变的 | **运行期/交付期**：违背“固定程序进镜像、动态数据靠挂载”原则，处理不同日志时无法复用同一镜像 | 镜像只保留编译产物，配置 `ENTRYPOINT ["/app/loglens"]`；运行时日志与报告通过外部 Bind Mount 挂载并由参数传递 | 连续分析两份不同日志无需重新执行 `docker build`，且 `docker inspect` 观察到的镜像 ID 保持不变 |
| **`CMD` 的 exec form** | `CMD ["./loglens /data/input.log /data/report.txt"]` | JSON 数组中的单个字符串元素会被自动按空格拆分为程序名与多个运行参数 | **运行期**：Linux 系统调用直接将整串带空格的文本误当成可执行文件名，导致找不到程序而报错崩溃（退出码 127/126） | 正确拆分 exec form 数组为 `ENTRYPOINT ["/app/loglens"]`，具体运行参数在 `docker run` 启动时追加传入 | 执行 `docker run --rm eesast-hw2026-loglens --version` 能正常输出 `loglens 1.0` 且返回退出状态码 `0` |
| **输入挂载权限** | `docker run -v $PWD:/data loglens` | 容器内部进程永远是安全的，绝不会误删或修改源数据 | **运行期**：未设置 `:ro` 标记，默认以读写（RW）挂载。若容器内代码存在 Bug 或恶意逻辑，宿主机原始日志将被修改或删除 | 对输入日志文件单独挂载，并显式指定只读权限 `:ro`（如 `-v "$ABS_INPUT":/input.log:ro`） | 在容器内尝试写入该文件时触发 `Read-only file system` 报错；分析前后宿主机原始日志的 MD5 值完全一致 |
| **宿主机暴露范围** | `docker run -v $PWD:/data loglens` | 将宿主机整个项目工作目录完整挂载给容器是安全且必要的 | **运行期**：将包含源代码、构建脚本及 Git 元数据的整个仓库以读写方式暴露给容器，破坏了安全隔离边界 | 实现最小化精准挂载，输入日志单独只读挂载，输出报告所在目录单独可写挂载（`-v "$ABS_REPORT_DIR":/output_dir`） | 检查 `docker run` 命令参数，挂载路径仅包含具体的日志文件与报告输出目录，仓库根目录未出现在挂载路径中 |
| **路径引用** | `run.sh` 中未加双引号保护的环境变量 `-v $PWD:/data` | 宿主机项目路径及后续参数路径中绝对不包含任何空格 | **运行期**：若项目存储在包含空格的目录，Bash 展开变量时会按空格将路径切碎为多个参数，导致 `docker run` 报语法错误 | 脚本中所有涉及路径与环境变量的地方统一用双引号包裹（如 `"$PWD"`、`"$ABS_INPUT"`、`"$ABS_REPORT_DIR"`） | 传入包含空格的路径（如 `"fixtures/team beta.log"` 与 `"reports/beta report.txt"`）运行脚本，能够正常解析并成功生成分析报告 |

## 3. 阶段顺序

如果直接执行 `audit/proposal/run.sh`，最先出现的失败是什么？修复它之后还会出现什么？按构建期和运行期说明顺序。

构建器表面成功，最先失败的是运行期。运行期中启动时候找不到可执行文件。修复之后会出现文件不存在。

## 4. 最终判断

必须修改：cmd参数格式，不修改就无法识别空格；在 CMD 中硬编码固定路径 /data/input.log，日志无法动态传入；在 run.sh 中每次分析都重新 docker build，每次运行都重新编辑镜像；脚本路径为加双引号，一旦包含空格就会报错
优化：FROM gcc:latest，当下能编译成功，但不稳定；COPY . .，会导致上下文庞大，但能成功编译；默认读写挂载，增加:ro只读，可以防止被篡改
可以保留：WORKDIR /app，设置工作目录

