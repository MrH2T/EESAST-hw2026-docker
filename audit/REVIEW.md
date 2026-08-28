# AI 方案审查

不要只写“错误”或给出修复后的命令。每项结论都要包含设计、假设、风险或失败阶段、修改和证据。

## 1. 方案建立的对象模型

用一张表或一段数据流说明该方案把程序、编译器、输入日志和报告分别放在何处。

该方案程序、编译器与.exe文件放到了镜像内部。此外，输入日志与报告放到/data这个bind mount中，由于初始没有.dockerignore且COPY的第一个参数直接采用根目录，所以会将所有的仓库中内容全部再次放入镜像中。

## 2. 逐项审查

至少审查以下方面：

| 检查对象 | 观察到的设计 | 隐含假设 | 风险或失败阶段 | 我的修改 | 验证证据 |
| --- | --- | --- | --- | --- | --- |
| 基础镜像标签 | FROM gcc:latest | gcc版本保持最新 | 使用者使用时高版本可能不兼容当前.cpp的语法 | FROM gcc:14-bookworm | 静态检查FROM是否为gcc:14-bookworm |
| build context 与 `COPY` | 都采用了当前根目录 | .dockerignore会排除掉所有不希望放的东西，只要存在在根目录下且没有被排除，就应当放到镜像中 | 如果.dockerignore写错，则会把不希望的东西放到了镜像里，容易导致越权行为 | build contest没有问题，但是COPY仅复制src/loglens.cpp | 镜像中找不到 fixtures、reports、.git 和审查材料 |
| 固定程序与运行时数据 | run.sh每一次都重新build | 镜像用一次就重新build | 构建时间较长，镜像几乎没有可复用性，失去其存在意义 | 改成正式项目中的build.sh与analyze.sh | 记录每一次的镜像SHA256，发现并未改变 |
| `CMD` 的 exec form | CMD ["./loglens /data/input.log /data/report.txt"] | Docker会进行字符串拆分 | Docker试图寻找一个叫做"./loglens /data/input.log /data/report.txt"这一串的可执行文件，从而no such file or directory报错 | CMD ["./loglens", "/data/input.log", "/data/report.txt"] | docker的容器正常启动 |
| 输入挂载权限 | 没加 readonly | 程序自觉不修改输入 | 如果程序出现意想不到的缺陷，或者使用者将输入文件放到报告路径里，会修改输入 | /data分为两个区域，一个只读，用于输入，一个读写，用于输出 | 容器内试图写/input.log，失败 |
| 宿主机暴露范围 | 直接把容器挂载到/data | 程序可信，并且需要访问整个/data | 程序如果被替换，可能引发安全问题 | 只暴露输入输出两个必要对象 | 试图读写，因没有权限而被拒绝 |
| 路径引用 | -v $PWD:/data | 用户的文件名没有空格 | 如果PWD返回值有空格，则Bash进行单词拆分 | 转换为绝对路径 | bash scripts/analyze.sh \
  "fixtures/team beta.log" \
  "reports/beta report.txt"正常运行 |

## 3. 阶段顺序

如果直接执行 `audit/proposal/run.sh`，最先出现的失败是什么？修复它之后还会出现什么？按构建期和运行期说明顺序。

最先出现的报错应该是容器启动器，因为找不到一个叫做"./loglens /data/input.log /data/report.txt"的可执行文件报错。

然后程序运行期找不到input.log，返回3

## 4. 最终判断

哪些设计可以保留，哪些必须修改，哪些只是优化而不是正确性要求？说明判断依据。

可以保留的设计：
- 使用仓库根目录作为 build context；
- 在镜像构建期间使用镜像内的 g++ 编译；
- 把可执行程序放进镜像；
- 使用 bind mount 让报告保留在宿主机。
必须修改的设计：
- gcc:latest；
- COPY . .；
- 构建和分析混在同一个脚本；
- 错误的 exec form；
- 输入没有只读保护；
- 整个仓库读写挂载；
- 未引用的 $PWD 和写死的输入输出路径；
- 没有 --rm；
- 镜像名不符合规定。
