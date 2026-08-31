# AI 方案审查

不要只写“错误”或给出修复后的命令。每项结论都要包含设计、假设、风险或失败阶段、修改和证据。

## 1. 方案建立的对象模型

用一张表或一段数据流说明该方案把程序、编译器、输入日志和报告分别放在何处。

AI 方案以 gcc:latest 作为镜像环境；COPY . . 将整个 build context 放入镜像；构建期在 /app 编译 loglens；运行时用 $PWD 将整个宿主机仓库读写挂到 /data；CMD 试图运行 ./loglens /data/input.log /data/report.txt。因此编译器、程序、输入、报告和无关仓库文件的边界混在一起。

## 2. 逐项审查

至少审查以下方面：

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| 基础镜像标签 | FROM gcc:latest | latest 永远代表同一环境 | 镜像可随时间变化 | 改为 gcc:14-bookworm | Dockerfile 的 FROM 和成功构建记录。 |
| build context 与 `COPY` | 从根目录构建并 COPY . . | 全部仓库文件都可进入镜像 | 构建期把无关/运行时文件带入镜像 | 仅 COPY src/loglens.cpp ...，用 .dockerignore 排除无关目录 | Dockerfile 和 .dockerignore；镜像内无样例日志。 |
| 固定程序与运行时数据 | 镜像复制 fixtures，运行又挂整个仓库 | 输入和报告可随镜像/容器混放 | 构建期固化输入，运行期暴露过多数据 | 程序在镜像；单个输入只读挂载；报告目录可写挂载 | 两份输入复用同一镜像，报告在 reports/。 |
| `CMD` 的 exec form | CMD ["./loglens /data/input.log /data/report.txt"] | 一个字符串会拆成程序和参数 | 运行期把整个字符串当可执行文件，首个失败 | ENTRYPOINT ["/usr/local/bin/loglens"]，运行时单独传两个参数 | --version 与两次分析成功。 |
| 输入挂载权限 | -v $PWD:/data 默认可写 | 容器不会改输入 | 运行期可能修改宿主机日志 | 输入单文件 readonly 挂载 | 输入分析前后 SHA-256 相同。 |
| 宿主机暴露范围 | 整个 $PWD 挂到 /data | 所有仓库文件都应给容器 | 暴露过多不必要的文件，且可写 | 	仅挂载输入文件与报告父目录 | 脚本只有两个精确 bind mount。 |
| 路径引用 | $PWD 未加引号 | 路径没有空格 | 路径含空格时 shell 分词，运行期失败 | 所有路径变量加双引号，使用 --mount "..." | team beta.log 与 beta report.txt 通过。 |

## 3. 阶段顺序

如果直接执行 `audit/proposal/run.sh`，最先出现的失败是什么？修复它之后还会出现什么？按构建期和运行期说明顺序。

从仓库根目录运行 bash audit/proposal/run.sh 时，Dockerfile 可构建，但容器首先在运行期失败：CMD 的数组只有一个元素，Docker 会寻找名为 ./loglens /data/input.log /data/report.txt 的可执行文件。修复为正确拆分的 exec form 后，/data/input.log 仍不存在（脚本挂载的是仓库根目录，样例日志实际在 fixtures/），随后在运行期因无法打开输入而失败。即使修复路径，该方案仍有 latest、宽泛 COPY、输入可写和整仓库暴露等潜在问题。

## 4. 最终判断

哪些设计可以保留，哪些必须修改，哪些只是优化而不是正确性要求？说明判断依据。

可保留：使用 gcc 镜像，并在构建期编译 C++ 程序。
必须修改：将 gcc:latest 改为固定标签；将 COPY . . 改为只复制源码；将单元素 CMD 改为正确拆分的 exec-form 入口；将 `$PWD` 的读写挂载改为单个输入文件只读挂载和报告目录可写挂载；传入真实存在且已引用的输入路径，并给 `$PWD` 加引号。
优化项：无。
判断依据：上述修改分别满足题目要求的稳定环境、最小构建输入、固定程序与运行时数据分离、正确启动、输入只读、避免整仓库暴露及含空格路径可用。