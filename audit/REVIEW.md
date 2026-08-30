# AI 方案审查

不要只写“错误”或给出修复后的命令。每项结论都要包含设计、假设、风险或失败阶段、修改和证据。

## 1. 方案建立的对象模型

用一张表或一段数据流说明该方案把程序、编译器、输入日志和报告分别放在何处。

编译器 	镜像内部	系统环境变量路径	
可执行程序 	镜像内部	/app/loglens	
输入日志 	宿主机	/data/input.log	
输出报告 	宿主机	/data/report.txt
## 2. 逐项审查

至少审查以下方面：

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| 基础镜像标签 | FROM gcc:latest | 最新版编译器向下兼容且稳定 | 编译阶段新版本可能不兼容 | 锁定版本，如FROM gcc:14-bookworm | 运行dockerimages |
| build context 与 `COPY` | COPY . . | 当前目录下所有文件都是编译所需的 | 构建时间长，有泄露宿主机文件风险 |增加.ignoredocker过滤日志，并按需COPY | 确认镜像内不含宿主机的测试日志 |
| 固定程序与运行时数据 | CMD ["./loglens /data/input.log /data/report.txt"] | 每次都处理相同名字的文件，并且每次都需要重建镜像 | 拖慢编译速度，并且功能狭窄 | 移除 CMD 路径，改由 docker run ... loglens "$INPUT" "$OUTPUT" 传参。 | 脚本成功处理 team-alpha.log 或 team-beta.log，未触发构建 |
| `CMD` 的 exec form | CMD ["./loglens /data..."] | 假设docker会按照空格来切割字符串 | 尝试寻找名称为 ./loglens /data... 的一整个文件，并报错 | 改用 ENTRYPOINT ["./loglens"] | 容器顺利启动并执行了 C++ 程序 |
| 输入挂载权限 | -v $PWD:/data | 程序安全无误 | 会损毁文件 | 将输入文件单独挂载并追加只读标签 | 容器内尝试执行 echo > /app/data/input.log 会报错 |
| 宿主机暴露范围 | -v $PWD:/data| 容器进程不会损毁无关宿主机文件 | 容器权限过高，会破坏宿主机环境 | 仅映射报告和日志文件 | 确认 Source 仅精确指向了需要的文件/目录 |
| 路径引用 | docker run -v $PWD:/data loglens | 外层目录不包含空格 | bash遇空格会截断参数，路径不全 | 涉及路径变量加上"" | 将工程文件夹重命名为包含空格的名称后，运行依然成功且无报错。 |

## 3. 阶段顺序

如果直接执行 `audit/proposal/run.sh`，最先出现的失败是什么？修复它之后还会出现什么？按构建期和运行期说明顺序。

构建期：可能出现拉取基础镜像层失败 运行期：首个失败为executable file not found，因为在json格式下，不会查找空格。下一个失败为Cannot open input，因为暴露范围为宿主机根目录，但日志位于fixtures/下，无法查找到input.log

## 4. 最终判断

哪些设计可以保留，哪些必须修改，哪些只是优化而不是正确性要求？说明判断依据。
可以保留的设计：WORKDIR /app，RUN g++ src/loglens.cpp -o loglens。代码逻辑无误，创建app目录，使用g++编译
必须修改：CMD ["./loglens /data/input.log /data/report.txt"]：exec不会识别空格，会将整串字符识别为文件名
-v $PWD:/data：一旦外部文件包含空格将会导致报错
要求宿主机文件必须映射到 /data/input.log：可能会导致程序找不到input.log而报错
优化：将 FROM gcc:latest 修改为 FROM gcc:14-bookworm：可以防止可能的不兼容情况
COPY . . 改为仅复制源码 COPY src/ ...，并补充 .dockerignore：避免不必要的性能浪费
