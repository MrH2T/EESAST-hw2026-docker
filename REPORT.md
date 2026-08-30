# LogLens 交付报告

> 姓名：黄宇熙
>
> 班级：无53
>
> 操作系统与 CPU 架构：Windows AMD64
>
> Docker 版本：Docker version 29.7.2, build a7dcaa6

## 1. 交付边界

### 1.1 数据与环境归属

完成下表。位置从镜像、容器可写层、bind mount、named volume 中选择；不使用的选项也要解释为什么不需要。

| 对象 | 选择的位置 | 管理者 | 进入容器视图的阶段 | 删除容器后是否保留 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 编译器 | 镜像|基础镜像  | docker build | 是 | 编译器属于固定环境，应进入镜像，在构建期即完成编译 |
| `loglens.cpp` | 镜像 | 镜像层 | docker build | 是 | 用于产生可执行程序的原代码，通过COPY指令进入镜像并保留 |
| `loglens` 可执行程序 | 镜像 | 镜像层 | docker build | 是 | 可执行程序属于固定环境，应进入镜像 |
| 输入日志 | bind mount | 宿主机 | docker run | 是 | 运行时输入，不进入镜像 |
| 输出报告 | named volume | 宿主机 | docker run | 是 | 由宿主机管理，容器结束后应存在，且将结果写入宿主机当前目录 |

### 1.2 工具选择

为什么这项交付使用 Docker？只发送 Conda 环境或完整虚拟机分别会增加什么缺口或代价？

docker通过镜像和容器，将程序和所需系统环境封装，保证了跨平台和宿主运行的一致性。只发送conda环境无法隔离操作系统的动态链接库，容易导致C++编译报错，存在环境隔离的缺口；虚拟机需要更大的客户操作系统，资源消耗大且低效。


### 1.3 可观察验收条件

写出至少四条可通过退出状态、输出、文件、镜像 ID 或镜像内容验证的条件。
镜像ID：处理两个不同的日志文件，检查两次的运行镜像ID需要相同，证明两次运行只有一次docker build
输出：标准输出需要为loglens 1.0，且退出状态码为0
镜像内容：输出内容中不能出现fixtures或report目录，这证明.dockerignore成功运行
文件：指定的输出报告需要出现在宿主机的对应目录中。因为容器启动带有 --rm 参数，容器会立刻销毁，报告文件如果依然存在于宿主机，证明 Write Bind Mount 配置正确且由宿主机管理。


## 2. 镜像构建

### 2.1 构建上下文

build context 是什么？Dockerfile 在哪里？`COPY` 的源路径由什么决定？`.dockerignore` 排除了哪些内容，为什么？
build context是执行build命令时，发送给docker的整体文件和目录环境
dockerfile的位置在仓库根目录下的docker/文件夹里
copy的源路径是相对于构建上下文的根目录决定的
.dockerignore拒绝二零fixtures/，reports/，.git/，audit/，排除他们可以当构建上下文发送给后台时，减少大量的测试数据和历史记录被传输过去，减少无用传输，也能防止动态数据被烧录进镜像。



### 2.2 构建期与运行期

哪些动作发生在构建期，哪些发生在每次容器运行时？为什么分析新日志不需要重新构建？

发生在构建期：
准备基础镜像层，将源代码 src/loglens.cpp 复制到镜像内部的工作目录中。

执行 g++ 编译命令，将源码转化为二进制可执行文件 loglens，并将其设为默认启动项。

将上述所有状态封装成一个镜像。

发生在每次容器运行时：

根据静态镜像的模板，建立容器环境。

建立 Bind Mount 数据通道：将宿主机上指定的某一份日志文件和报告输出目录映射到容器内部。

运行容器内的 loglens 程序。程序读取挂载进来的日志，将结果写入挂载的输出目录。

程序运行结束后，因为带有 --rm 参数，容器被立刻销毁，但生成的报告留在了宿主机上。

为什么分析新日志不需要重新构建？
由于包含固定环境和可执行程序的镜像已经build完成了，当待分析的日志输入时，仅需要通过bind mount将数据输入进去并输出就好了。

### 2.3 镜像证据

记录镜像构建结果、`--version` 输出，并说明如何确认运行时日志和报告没有被写入镜像。

 构建结果：
 bash scripts/build.sh
[+] Building 2.9s (2/2) FINISHED    
version输出：
PS C:\Users\13821\EESAST-hw2026-docker> docker run --rm eesast-hw2026-loglens --version
loglens 1.0    
确认方式：
1.检查.dockerignore文件，确认输入输出目录被显示声明拦截
2.执行 docker run --rm --entrypoint ls eesast-hw2026-loglens -la /app。如果输出列表中只有编译产物 loglens 和源码目录，则正常
3.检查宿主机上的报告文件是否生成


## 3. 运行时数据流

### 3.1 数据流

用文字或图说明：宿主机输入文件、只读挂载点、容器进程、可写输出目录和宿主机报告之间的关系。

宿主机输入文件通过只读挂载，映射为容器内的只读挂载点。容器进程从该只读挂载点读取日志，在独立环境中执行代码。容器进程将分析结果写入其内部的可写输出目录。由于该目录与宿主机双向联通，数据就会直接化为宿主机上的报告文件。

### 3.2 不变量

给出证据说明：输入未修改、报告在容器删除后仍存在、两份日志使用同一镜像处理、带空格路径可以工作。

输入未修改：输入前hash值：341D6B268AA4CE186E68993DC9C79D7C0A0F45C428F912C0FC26C1120914F279
           输入后hash值：341D6B268AA4CE186E68993DC9C79D7C0A0F45C428F912C0FC26C1120914F279
           证明输入文件未修改
报告在容器删除后仍存在：检查历史容器
PS C:\Users\13821\EESAST-hw2026-docker> docker ps -a
CONTAINER ID   IMAGE                             COMMAND                   CREATED        STATUS                    PORTS     NAMES
1934b53f14d6   docker/welcome-to-docker:latest   "/docker-entrypoint.…"   15 hours ago   Exited (0) 13 hours ago             welcome-to-docker
只有docker desktop的初始容器存在，且下列输出结果仍然存在
total=6
info=2
warning=2
error=2
other=0
两份日志使用同一镜像处理：查询初始镜像ID值：a6ece5b530bc
 bash scripts/analyze.sh fixtures/team-alpha.log reports/out1.txt，使用该命令查询两次日志后没有出现build命令，说明没有重复构建镜像
 最后再次查询ID值，仍为a6ece5b530bc，说明使用同一镜像处理
 带空格路径可以工作：使用cp将已存在日志复制到有空格的文件中，并使用analyze进行分析，完成后，使用echo $LASTEXITCODE查看状态码，为0，说明可以工作

### 3.3 失败行为

参数缺省：输入缺省参数的命令，如bash scripts/analyze.sh fixtures/team-alpha.log，则报错Usage: scripts/analyze.sh <input.log> <report.txt>，且状态码为2不为0.
输入不存在：传入不存在的输入文件名，并提供完整输出途径bash scripts/analyze.sh fixtures/ghost-file.log reports/ghost-out.txt，则报错Input file does not exist: fixtures/ghost-file.log，状态码为2不为0



## 4. 可复现性结论

另一位同学只获得仓库时，应按什么顺序重建和验证？列出仍依赖宿主机的条件，以及 Docker 不能替你固定的外部因素。

使用git clone将仓库拉取到本地，使用bash scripts/build.sh进行镜像的构建，再执行docker run，如果成功输出1.0，则说明重建成功。
条件：宿主机需安装docker desktop，需要能够解析bash的环境，如wsl，且在analyze时需要对输入的日志文件有读取权限，对要输出的地址具有写入权限。
外部因素：网络环境，宿主机操作架构，文件系统格式限制

## 5. 可选挑战

未完成可留空。若完成，说明它改变了什么边界、如何验证，以及是否引入新的平台假设。
