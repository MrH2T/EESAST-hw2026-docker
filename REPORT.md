# LogLens 交付报告

> 姓名：张以昶
>
> 班级：未央57
>
> 操作系统与 CPU 架构：Windows 11、x64
>
> Docker 版本：29.7.2

## 1. 交付边界

### 1.1 数据与环境归属

完成下表。位置从镜像、容器可写层、bind mount、named volume 中选择；不使用的选项也要解释为什么不需要。

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像 | 基础镜像维护者 | 构建期 | 是 | 	gcc:14-bookworm 提供固定编译环境。 |
| `loglens.cpp` | 镜像 | 仓库、Dockerfile | 构建期 | 是 | 它是固定构建输入，用于镜像内编译。 |
| `loglens` 可执行程序 | 镜像 | Dockerfile | 构建期 | 是 | 运行时不依赖宿主机编译器。 |
| 输入日志 | bind mount | 宿主机用户 | 运行期 | 是 | 日志会变化，不能固化进镜像。 |
| 输出报告 | bind mount | 宿主机用户 | 运行期 | 是 | 报告需在容器删除后保留。 |

### 1.2 工具选择

为什么这项交付使用 Docker？只发送 Conda 环境或完整虚拟机分别会增加什么缺口或代价？

Docker 将编译器、源码编译过程、可执行程序和入口统一为可重建镜像。Conda 主要管理用户态软件包，不能提供需要的镜像交付、进程及文件系统隔离和挂载边界；完整虚拟机携带独立操作系统和内核，存储、启动和维护成本更高。

### 1.3 可观察验收条件

写出至少四条可通过退出状态、输出、文件、镜像 ID 或镜像内容验证的条件。

1. 从仓库内容可重新构建镜像，构建命令以状态码 0 结束。
2. 同一镜像在不重新构建的情况下处理两份不同宿主机日志；两次分析前后的镜像 ID 相同。
3. 输入日志以只读挂载提供，分析前后内容不变。
4. 报告写回宿主机指定目录；使用 --rm 删除容器后，报告仍然存在。

## 2. 镜像构建

### 2.1 构建上下文

build context 是什么？Dockerfile 在哪里？`COPY` 的源路径由什么决定？`.dockerignore` 排除了哪些内容，为什么？

(1)build context 是仓库根目录 ROOT_DIR。
(2)Dockerfile 位于 docker/Dockerfile。
(3)COPY 的源路径相对 build context。
(4).dockerignore 排除 .git、fixtures/、reports/、audit/、tests/、.env 和 .env.*，避免运行时数据、审查材料、测试、Git 数据和环境变量文件进入构建上下文。

### 2.2 构建期与运行期

哪些动作发生在构建期，哪些发生在每次容器运行时？为什么分析新日志不需要重新构建？

(1)构建期拉取 gcc:14-bookworm、复制 src/loglens.cpp、编译并设置入口。
(2)运行期挂载一份输入日志和报告目录，再运行 loglens。
(3)新日志不改变镜像中的编译器或程序，只替换 bind mount 的输入，因此不需要重新构建。

### 2.3 镜像证据

记录镜像构建结果、`--version` 输出，并说明如何确认运行时日志和报告没有被写入镜像。

(1)/mnt/d/shupei/EESAST-hw2026-docker$ docker image inspect --format '{{.Id}} {{.Created}}' eesast-hw2026-loglens
sha256:30ddbfaf2e216183426275e322a7106be814aec53e2d1765a389f3751b112969 2026-08-29T14:09:59.332620543Z

(2)/mnt/d/shupei/EESAST-hw2026-docker$ docker run --rm eesast-hw2026-loglens --version
loglens 1.0

(3)在运行日志分析前后分别执行 docker image inspect --format '{{.Id}}' eesast-hw2026-loglens，两次结果镜像 ID 相同；在宿主机 reports/ 目录确认报告文件存在。

## 3. 运行时数据流

### 3.1 数据流

用文字或图说明：宿主机输入文件、只读挂载点、容器进程、可写输出目录和宿主机报告之间的关系。

宿主机输入文件以只读 bind mount 挂到 /input/input.log；容器主进程 loglens 读取该路径；宿主机报告目录以可写 bind mount 挂到 /output；程序写入 /output/<报告文件名>，该文件立即落在宿主机报告目录。容器使用 --rm，退出后删除；宿主机报告保留。

### 3.2 不变量

给出证据说明：输入未修改、报告在容器删除后仍存在、两份日志使用同一镜像处理、带空格路径可以工作。

交互记录：
/mnt/d/shupei/EESAST-hw2026-docker$ sha256sum 'fixtures/team-alpha.log' 'fixtures/team beta.log'

341d6b268aa4ce186e68993dc9c79d7c0a0f45c428f912c0fc26c1120914f279  fixtures/team-alpha.log
443a1ea70ed5229cb72e84e1a166719c2268feaeca71927cf471d99dfc0b42e6  fixtures/team beta.log

/mnt/d/shupei/EESAST-hw2026-docker$ docker image inspect --format '{{.Id}}' eesast-hw2026-loglens

sha256:e45ad88f8ff84f4dc6f1f5f397967a7d14c0c53c9a713ba4858fe1de36427a48

/mnt/d/shupei/EESAST-hw2026-docker$ bash scripts/analyze.sh 'fixtures/team-alpha.log' 'reports/alpha.txt'

/mnt/d/shupei/EESAST-hw2026-docker$ bash scripts/analyze.sh 'fixtures/team beta.log' 'reports/beta report.txt'

/mnt/d/shupei/EESAST-hw2026-docker$ docker image inspect --format '{{.Id}}' eesast-hw2026-loglens

sha256:e45ad88f8ff84f4dc6f1f5f397967a7d14c0c53c9a713ba4858fe1de36427a48

/mnt/d/shupei/EESAST-hw2026-docker$ sha256sum 'fixtures/team-alpha.log' 'fixtures/team beta.log'

341d6b268aa4ce186e68993dc9c79d7c0a0f45c428f912c0fc26c1120914f279  fixtures/team-alpha.log
443a1ea70ed5229cb72e84e1a166719c2268feaeca71927cf471d99dfc0b42e6  fixtures/team beta.log

/mnt/d/shupei/EESAST-hw2026-docker$ ls -l reports/alpha.txt 'reports/beta report.txt'

-rwxrwxrwx 1 zyc30 zyc30 41 Aug 29 23:20  reports/alpha.txt
-rwxrwxrwx 1 zyc30 zyc30 41 Aug 29 23:21  'reports/beta report.txt'

两次哈希相同证明输入未修改；两次镜像 ID 相同证明未重建；报告存在于 reports/ 证明容器删除后仍保留；第二次命令证明含空格路径可用。

### 3.3 失败行为

输入不存在、报告目录不可写或参数不足时分别应发生什么？至少实际验证其中两项。

输入不存在时输出 Input file does not exist: ... 并以状态码 2 退出；报告目录不可写时，mkdir -p 或容器写入失败，脚本因 set -e 以非零状态退出；参数不足时脚本输出 Usage: ... 并以状态码 2 退出。
验证：
`/mnt/d/shupei/EESAST-hw2026-docker$ bash scripts/analyze.sh; echo $?`

Usage: scripts/analyze.sh <input.log> <report.txt>
2
`/mnt/d/shupei/EESAST-hw2026-docker$ bash scripts/analyze.sh fixtures/not-found.log reports/none.txt; echo $?`

Input file does not exist: fixtures/not-found.log
2

## 4. 可复现性结论

另一位同学只获得仓库时，应按什么顺序重建和验证？列出仍依赖宿主机的条件，以及 Docker 不能替你固定的外部因素。

(1)依次执行：克隆仓库，安装并启动 Docker，运行 bash scripts/build.sh，运行 docker run --rm eesast-hw2026-loglens --version，再运行两条 bash scripts/analyze.sh ...，最后运行 bash tests/verify.sh。
(2)宿主机仍需提供 Docker 服务、兼容 CPU 架构、网络以拉取基础镜像，以及可读输入/可写输出目录。
(3) Docker 不能固定宿主机内核、CPU 架构、网络状态、Docker 服务状态和运行时挂载文件内容。

## 5. 可选挑战

未完成可留空。若完成，说明它改变了什么边界、如何验证，以及是否引入新的平台假设。
