# VeloDisk

VeloDisk 是面向 HarmonyOS 2in1/PC 的本地存储健康与性能工具，基于 [DiskInfo](https://github.com/IChuJianI/DiskInfo)（以及华为应用市场上已上架的 DiskInfo 应用）继续开发，并在其基础上增加了 **USB-NVMe 硬盘盒** 的 SMART 读取、**CrystalDiskMark 风格测速**、本机与外接设备下拉选择、TXT/PNG 报告和三套可切换界面风格。特别感谢李晨与 DiskInfo、hiyohiyo 与 CrystalDiskInfo / CrystalDiskMark。

> VeloDisk 是独立项目，不是上游 DiskInfo、CrystalDiskInfo 或 CrystalDiskMark 的官方版本，也不与其共享包名或签名。当前包名为 `com.damncabbage.velodisk`；发布签名需用新的 bundleName 重新生成 Profile。开发者：王松林，联系邮箱：`damncabbage@163.com`。

> **开发版本策略**：当前开发版固定为 `versionName 0.9.0`，后续开发修复不再修改 versionName；正式上线时统一改为 `1.0.0`。`versionCode` 目前为 `1006002`，不再随每次修改递增。由于 VeloDisk 已改用新的 `com.damncabbage.velodisk`，安装排序不再与旧包名的 1.6.1 相关；它作为独立应用安装，不会覆盖旧 DiskInfo NVMe。下方 1.5.x / 1.6.x 是开发阶段的历史记录，不是发布计划。

## 开源仓库

VeloDisk 以 MIT 许可在 GitHub 公开。源码、问题反馈和开发文档统一托管在 **[WangSonglin992/VeloDisk](https://github.com/WangSonglin992/VeloDisk)**。

- 问题与建议：[Issues](https://github.com/WangSonglin992/VeloDisk/issues)
- 参与开发：[CONTRIBUTING.md](CONTRIBUTING.md)
- 私下报告安全问题：[SECURITY.md](SECURITY.md)
- 许可证：[LICENSE](LICENSE)

应用内“关于 → 开源与致谢”已登记同一仓库地址，点击链接会在系统浏览器中打开；若设备没有可用浏览器，则回退为复制链接。

## VeloDisk 品牌与界面重设计（当前）

- **独立品牌**：应用名、启动页、关于页和报告统一使用 **VeloDisk**；原创新图标为墨靛底色、青紫速度仪表弧与 V 字标记，已替换桌面图标、启动图标和应用市场图标。新图标预览见 `icon-build/preview_512.png`，设计规范见 `.superdesign/velodisk-design-system.md`。**AGC 2in1 应用图标上传 `store/icon/appgallery_icon_1024.png`**（1024×1024、约 0.3 MB、RGB 无透明通道；素材规范也接受 216×216）；`appgallery_icon_216.png` 为备用尺寸。带透明圆角的预览图和原 400px 上传图均不符合当前规范，其中 400px 文件已从仓库移除。
- **信息架构**：2in1/PC 外壳使用 **88vp 窄图标导航轨**（品牌图标、概览、设备、性能、底部关于），不再复用 DiskInfo 的硬盘列表侧栏；首页改为品牌 Hero、我的设备概览、空状态、统一高度且图标/标题/说明居中的三张功能卡片、界面风格快捷切换和本地隐私提示。
- **界面风格切换**：概览页新增 Studio / Aurora / Midnight 三段式切换条，点击立即生效并持久化；设置 → 外观仍保留带预览的详细选择。三者共用 VeloDisk 新信息架构，同时保留各自不同的圆角、卡片表面、强调色和明暗表现。
- **读取范围与确认说明**：点击读取后先显示 USB 型号组选择框；只有勾选的组会被扫描和接管，未勾选的组保持挂载。警告弹窗使用自定义排版，并将“这是当前 HarmonyOS 的接口限制，不是软件故障”放在独立的原因卡片中；三张编号说明分别解释先安全弹出所选组、只有所选组的卷未挂载才会接管 USB 接口、读取结束后重新连接。弹窗明确说明应用不会强制卸载仍挂载的磁盘，并提醒读取期间不要拔出所选设备。
- **序列号隐私**：磁盘信息中的序列号默认只保留前半部分，后一半用 `•` 隐藏；点击该字段旁的眼睛图标可在完整值与半隐藏值之间切换。旧的全局“隐藏序列号”开关已被移除，改为在导出面板中按次选择是否隐藏部分序列号；该选择同时作用于 TXT 和 PNG 健康报告，默认开启。
- **警告弹窗适配窗口高度**：标题和“取消 / 确认读取”操作区固定，只有中间原因与注意事项区域滚动；滚动区高度按当前窗口高度计算，按钮不会再被内容顶出屏幕。
- **读取性能**：多块 USB 外接盘并行探测；LUN 0 已是磁盘时不再查询 LUN 1；非磁盘 LUN 不再进入 ATA/NVMe 命令矩阵；休眠机械盘的 NOT READY 等待提升为每设备一次、最长 9 秒，不再在每条 ATA 命令和每组兼容模式里各自等待，也不再为 ATA 失败重跑整轮扫描。
- **数据安全（2026-12-30，当前为“先选择目标组、安全弹出、后读取”）**：复盘 4 TB 外接 HDD 的 NTFS 根目录索引损坏后，确认旧代码存在“外接测速创建/删除根目录临时文件后未确保目录元数据落盘，紧接着 SMART 读取强制卸载”的高风险链，无法排除应用参与。当前 SMART 读取先由用户选择 USB 型号组：显示读取确认前，以及 USB 授权完成后启动 Worker 前，各调用一次 `UsbReadScope.checkReady(selectedGroups)`；只有所选组当前报告的卷均为未挂载（`state === 0`）才继续，否则只提示安全弹出所选组。未勾选的组不参与门控、扫描或接管。查询失败、存在未挂载状态不明的已挂载卷时同样拒绝（fail closed）。应用不会再把仍挂载的外接卷当作可强制接管的磁盘。外接写入测速仍保留，但开始前会检查目标卷是否可观察到写入，且每次都要确认写入风险；原生测速文件在发布终态前执行 `fdatasync`、删除、同步父目录，最后才关闭文件句柄。该测速检查仍只能覆盖卷状态和容量变化，无法覆盖所有并发写入；详见 [DATA-SAFETY-INCIDENT.md](DATA-SAFETY-INCIDENT.md)。
- **接口归还与弹出边界**：SMART 结束时应用归还 USB 接口；`releaseInterface` 不保证 `usb-storage` 自动重绑或卷自动挂载，底层重绑/设备重置只是非公开保证的 best-effort 尝试，未恢复时提示重新插拔。外接测速的写入和最终清理期间，系统可能因文件占用返回忙并拒绝弹出，但应用无法保证拦截系统强制弹出或物理拔盘；请等测速完成且没有清理警告后再安全弹出。
- **致谢**：关于页显示版本、开发者、`damncabbage@163.com` 和新包名；“开源与致谢”单独感谢开源项目，并明确列入**华为应用市场已上架的 DiskInfo**（李晨 / Li Chen，`com.52wfun.diskinfo`）、DiskInfo 开源项目、CrystalDiskInfo 与 CrystalDiskMark。VeloDisk 与这些项目没有官方关联或背书关系。
- **当前状态**：五组离线测试通过；ArkTS、arm64 原生与 HAP 打包通过。受本环境签名材料权限限制，真机安装与界面截图仍需在 DevEco 用新 bundleName 签名后验证。华为应用市场的旧宣传截图已移除，需在真机确认新界面后再重新截取。
- **设备支持范围**：当前发行包在 manifest 中仅声明并支持 HarmonyOS `2in1`（PC/二合一），不声明手机或平板，应用市场分发也仅面向该设备形态。手机/平板相关响应式分支和 [PHONE-TEST.md](PHONE-TEST.md) 仅作为历史试验记录保留，不属于当前功能声明、分发范围或验收项。

## 新增内容

- 识别 USB-NVMe 硬盘盒，通过 USB Mass Storage BOT 的 SCSI 厂商透传读取 SMART：
  - **JMicron JMS583**（USB VID `0x152D`）：0xA1 命令，512 字节 NVMe 命令负载，命令 + 数据 + 512 字节响应三阶段；若 4 KiB Identify Controller 数据阶段返回硬件错误，会再做一次 512 字节只读回退；
  - **Realtek RTL9210 系列**（USB VID `0x0BDA`）：0xE4 命令，长度放在 CDB `[1..2]`（部分 RTL9220 变体需要额外的模式切换，本 fork 未实现）；
  - **ASMedia ASM2362**（USB VID `0x174C`）：0xE6 命令。
- 读取 NVMe **Identify Controller**（0x06 / CDW10=1）、**Identify Namespace**（0x06 / CDW10=0 / NSID=1）和 **SMART/Health Log**（0x02 / NSID=0xFFFFFFFF / CDW10=0x007F0002 / 512 字节）。
- 当 INQUIRY 或 USB 产品名中包含 `NVMe` 时自动走 NVMe 分支；其他设备保留上游 ATA 分支。
- NVMe 盘在 SMART 表中只显示 ID、属性名称和原始值；ATA 的“当前值/最差值/阈值”三列对 NVMe 不适用，界面会自动隐藏。
- 读取失败时，“诊断”页会保留各桥接协议的具体错误，方便继续适配固件差异。
- SMART/Identify 探测仍然只处理外接 USB 盘，不检测内置 NVMe 盘；测速目标通过应用内设备列表选择本机存储或已挂载的外接卷。当前发行包仅支持 2in1/PC，其他设备形态不在支持范围。
- 顶部工具栏新增“测速”入口，使用 CrystalDiskMark 的默认与 NVMe SSD 两组测试项，详见下文。
- 界面提供 **Studio / Aurora / Midnight**（内部键 classic / crystal / nocturne）三种可切换风格，覆盖概览、设备、测速、设置、诊断、关于与导出面板；浅色/深色模式仍然独立生效。VeloDisk 品牌重设计采用窄图标导航轨、设备概览首页和独立的开源致谢区。
- 1.6.0 将“读取硬盘 / 结束读取”“导出”等操作移入顶部标题栏、与诊断/设置并列，不再占用内容区；“读取硬盘”成功后会在同一位置变为“结束读取”。测速入口移入左侧栏，与首页/硬盘并列；窄窗口保留标题栏测速图标。
- 1.6.0 测速结果改为 CrystalDiskMark 风格的横向柱状展示：Read / Write 使用不同数据颜色、按本次测试最高吞吐量缩放柱长，并保留 MB/s、IOPS 与延迟信息。
- 1.6.1 修复测速临时文件被直接以 `file://docs/...` URI 打开导致 `13900002 No such file or directory` 的问题（打开前转换为路径并按外接盘挂载路径回退）；测试文件在测速结束后删除。为修复 PC 外接测速回归，当前版本恢复为自动外接目标加既有候选路径。
- 1.6.1 修复“结束读取”会话期间导出按钮被误禁用的问题；顶部按钮行设置 56vp 标题栏高度并垂直居中；应用最小化/退到后台不再取消 SMART 读取会话或释放 USB 接口（只有窗口/Ability 真正销毁时才释放），不会因最小化重新弹回硬盘。
- 1.6.0 支持从健康页和测速页导出 **TXT / PNG** 报告（见下文）。
- 1.6.0 修复了机械硬盘的 ATA PASS-THROUGH(16) SMART 命令字段顺序，并为休眠后首次读取增加 NOT READY 等待重试；机械盘的健康/寿命与温度语义也做了修正（见下文）。

## 当前限制与验证状态

- 仅支持 USB BOT（Bulk-Only Transport）；如果硬盘盒只暴露 UAS 接口，本实现不适用。
- 没有实现 NVMe self-test、error log、unsupported log 等扩展日志；只读取标准 SMART/Health Log 与 Identify 数据。
- **离线协议测试已通过**（`tests/nvme-protocol/`，使用模拟 BOT 设备覆盖 JMicron 三阶段响应、瞬时 Identify 重试、512 字节回退、Realtek 正常与回退路径、ASMedia）。
- **NVMe 读取已在真机验证**：在一台 HarmonyOS PC + USB-NVMe 硬盘盒上成功读取到 Identify 与 SMART/Health Log 数据。1.4.0 将 USB 读取移入 Worker 并加入结束读取按钮，用于修复 1.3.0 真机上出现的 `THREAD_BLOCK_6S`（主线程停在同步 `claimInterface`）。
- 1.4.1 把 USB 授权弹窗改到主线程请求（20 秒超时），Worker 只校验权限并执行 USB 读取；Worker 启动后先发回执，20 秒内没有回执会自动终止并提示。
- 1.4.2 修复了 1.4.0/1.4.1 点击读取后一直转圈的实际根因：这两版的 HAP 中打包了旧版 `libdiskinfo.so`，缺少 `setScanCancelled` / `isScanCancelled`，导致 `scan()` 启动早期抛出 `TypeError` 并被静默吞掉，Worker 从未启动。现在清理构建缓存并重新打包 native 库，同时在 JS 侧检查 native 接口是否齐全；缺失时显示明确错误而不是无限转圈。`EntryAbility.onBackground` 也增加了兼容保护，缺少导出时不再崩溃退出。
- 1.4.2 已在真机上成功用 Worker 完成 NVMe SMART 读取（WD_BLACK SN7100 1TB，温度 29 °C、寿命 100%）。
- 1.4.3 针对首次读取时 JMS583 返回临时 NVMe Identify 失败的问题增加重试：Identify Controller 对可恢复错误最多尝试三次；整轮扫描仍失败时，自动关闭会话、重新申请权限并再完整读取一次。读取成功后保持 USB 会话，页面显示常驻的“结束读取”按钮，只有点击该按钮（或应用退到后台/页面关闭）才归还接口；系统是否自动恢复挂载不受应用保证，若外接盘未重新出现需重新插拔。读取过程中的按钮改为“停止读取”。
- 1.4.4 调整了操作位置：移除底部悬浮的“结束读取”层，改为页面顶部固定操作栏。读取入口改成带图标的实心按钮“读取硬盘”，并移除标题栏里的刷新图标；读取中显示“停止读取”，读取成功后显示“结束读取”。读取或会话保持期间“读取硬盘”保持可见但禁用，避免误触和并发占用。
- 1.5.0 合入 CrystalDiskMark 风格测速：新增顶部“测速”入口、测速页面、文件夹选择、测试配置与结果展示；原生层新增多线程并发 I/O 引擎，支持预热、多轮正式测试、最好成绩、取消、进度和错误报告。测试期间不允许进入 SMART 读取，反之亦然；应用退到后台时取消测速。
- 当前开发环境的命令行没有签名目录访问权限，不能替代 DevEco Code 签名；真机安装包需要在 DevEco Code 中构建。
- 部分硬盘盒固件会过滤或限制 NVMe 管理命令；这类设备即使协议正确也可能读不到 SMART。诊断页会记录 USB 厂商/产品 ID、bcdDevice、接口 class/subclass/protocol 与具体 SCSI 错误；如 JMS583 返回硬件错误，先重新插拔硬盘盒后再试。
- 1.5.0 测速功能已经完成 arm64 原生编译、ArkTS 编译和打包检查，但当前开发环境无法签名安装，尚未完成真机验证。
- 1.6.0 完成 arm64 原生编译、ArkTS 编译、TXT/PNG 报告离线测试与 ATA/HDD 协议测试；用户已用 DevEco 签名在真机安装并反馈截图。当前开发环境仍没有可用的签名材料，无法自行安装验证 1.6.1 的修复。

## 界面风格、导出与机械硬盘（1.6.0）

### 三种界面风格

在“概览 → 界面风格”中可直接切换，也可在“设置 → 外观”查看带预览的详细选项；选择会立即保存，无需重启：

- **Studio**（内部键 `classic`）：原有扁平布局，继续使用设置里的强调色；VeloDisk 默认强调色为 Velo Violet `#6D5BFF`。
- **Aurora**（内部键 `crystal`）：明亮玻璃质感，圆角更大，冰蓝强调色；深色模式使用“Mist”深蓝玻璃。
- **Midnight**（内部键 `nocturne`）：深色技术仪表风格（浅色模式为 Daylight lab），小圆角、等宽数字、绿色强调色。

三种风格共用同一信息架构与全部功能，浅色/深色模式和语言独立生效。强调色选择只影响 Studio。2in1 窗口宽度 ≥ 840vp 时使用窄图标导航轨外壳；当前发行包仅声明 2in1，手机与平板不在支持范围。

### 导出报告

- 健康页顶部操作栏“导出”、测速页结果卡片“导出报告”可打开导出面板，选择 **TXT** 或 **PNG** 后由系统 `DocumentViewPicker` 选择保存位置，不需要额外存储权限。
- 健康报告包含磁盘型号、总线/容量/健康状态、健康/温度/寿命/通电时间、设备信息与完整 SMART 属性表。报告遵循十进制/十六进制原始值和摄氏/华氏设置；导出面板可选择是否隐藏部分序列号（默认隐藏）。
- 测速报告包含配置、目标目录、测试结果（读写 MB/s、IOPS、平均延迟）以及缓存、并发降级、临时文件清理等警告。
- TXT 使用 UTF-8（带 BOM）和 CRLF，方便 Windows 记事本打开；PNG 使用独立的白底报告版式、真实应用图标和动态高度，不依赖可见组件截图。
- 生成或保存失败会在导出面板内显示原因，可重试；取消系统保存面板不会创建文件。

### 机械硬盘支持范围

- **外接 USB-SATA 机械硬盘：支持**。使用现有的 USB BOT + SCSI ATA 透传、IDENTIFY 与 SMART READ DATA / READ THRESHOLDS 路径，读取型号、容量、旋转速率、温度、通电时间与 SMART 属性。需要硬盘盒支持 SAT/SMART 透传（仅支持 UAS 的硬盘盒仍不适用）。
- **内置机械硬盘 / 内置 SATA 盘：不支持 SMART 读取**。当前应用只探测 USB 外接盘；API 26 没有可用的公开内部磁盘 SMART/温度接口，测速页仍可选择“本机存储（应用目录）”做 I/O 测速。
- 机械盘的“状况指数”由归一化 SMART 属性估算，不是 SSD 那样的磨损寿命，界面和报告会明确标注“估算”。
- 若硬盘盒不返回 SMART 阈值，健康状态显示为“未知”，但 SMART 属性仍会显示；界面会明确说明阈值不可用。
- 1.6.0 修复：ATA PASS-THROUGH(16) 的 LBA Low/Mid/High 字节顺序（此前会导致只实现 ATA16 的桥接器能读 IDENTIFY 但 SMART 失败）；另修正了保留的旋转速率值被当作 RPM、以及 0xF3（部分机械盘为 G-Sense Error Rate）覆盖真实温度的问题。休眠机械盘现在在设备层单次等待并轮询就绪状态，避免逐命令等待拖慢多盘读取。
- 测到机械盘时，健康页会提示使用 Default 测速配置；应用不会强制更改用户选择的配置。

## 硬盘测速（CrystalDiskMark 风格）

测速入口位于 2in1/PC 左侧导航轨的“性能”，仅在当前没有 SMART 读取会话时可用。目标通过应用内设备下拉栏选择：本机目标为应用私有 `filesDir`；外接卷由系统卷信息枚举，自动目标使用 `file://docs/storage/External/<uuid>` 以及 `FileUri` 转出的真实路径候选。当前发行包仅在 2in1/PC 上提供外接盘测速；开始外接盘测速前会检查目标卷是否存在可观察的写入活动，并要求确认写入风险。**写入测试和最后清理期间不要在系统中弹出或拔盘**：系统可能因文件打开而拒绝弹出，但 VeloDisk 无法保证拦截强制弹出或物理拔盘；请等测速完成、没有清理警告后再安全弹出。测速结束后若要读取 SMART，需要在读取范围中勾选对应型号组并先安全弹出该组。

- **测试配置**：内置 `Default (CDM)` 与 `NVMe SSD` 两组配置，测试项名称、块大小、队列深度和线程数对应 CrystalDiskMark：
  - Default：`SEQ1M Q8T1`、`SEQ1M Q1T1`、`RND4K Q32T1`、`RND4K Q1T1`；
  - NVMe SSD：`SEQ1M Q8T1`、`SEQ128K Q32T1`、`RND4K Q32T16`、`RND4K Q1T1`。
- **默认参数**：测试文件 1 GiB，测试次数 3，单次测量 5 秒，测试间隔 5 秒。测试文件大小可选 16 MiB 至 64 GiB，测试次数可选 1 至 9。默认次数 3 跟随 CrystalDiskMark 9.0.0 的默认值。
- **测量方式**：每项先执行一次不计分的预热，再执行 N 次正式测量；先完成所有读取测试，再执行所有写入测试。每次正式测量记录吞吐和平均延迟，最终显示正式测量中最高的吞吐，以及最低的平均延迟。吞吐单位为十进制 MB/s（10^6 bytes/s），同时显示 IOPS 和平均延迟（μs）。
- **测试文件**：在所选设备的目标目录创建 `VeloDiskBench-*.tmp`，用随机数据填充后执行测试。ArkTS 优先使用 `fileUri.FileUri(uri).path` 转出的真实路径（外接卷同时尝试 `/storage/External/<id>` 与 `/mnt/data/external/<id>`），避免直接把 `file://docs/...` URI 交给 `fs.open(CREATE)`。ArkTS 打开文件并启动原生任务后，**保留自己的文件句柄直到原生清理和 ArkTS 终态清理都结束**；原生层使用自己的描述符副本，**不会在任务运行期间 unlink 文件**：外部/FUSE 卷上提前删除目录项会让原生填充线程的 `pwrite` 报 `ENOENT`。文件保持链接到任务结束，再由原生 `PathCleanup` 和终态 ArkTS 清理删除。原生收尾先进入明确的 `cleanup` 阶段：执行 `fdatasync`，保持句柄打开时 `unlink` 并 `fsync` 父目录，最后关闭原生句柄；若打开时无法删除，会在关闭后先重试一次再发布终态。ArkTS 的异步清理完成后才关闭自己的句柄，避免在“清理中”留下没有打开句柄保护的窗口。界面在此期间显示“正在清理临时文件，请勿弹出或拔出”，不再沿用上一个测试阶段或提前显示“测速完成”。系统仍可能允许强制弹出或用户物理拔盘，应用不能把句柄占用当作可靠的弹出锁。如果路径删除不被允许，服务会改用系统文件管理服务的 `deleteToTrash(uri)` 把测试文件移入回收站；回收站中的文件在清空之前仍占用空间，界面会明确提示。如果两条路径都失败，服务会保留路径并在后续任务结束时重试，界面显示需要手动删除的路径。开始前会尽力查询可用空间，但如果 URI 转换或剩余空间查询不受支持，会跳过该检查，空间不足也可能在填充阶段才报错。
- **缓存控制**：优先使用 `OpenMode.UNCACHE` 打开测试文件，回退到普通读写时显示“结果可能偏高”。原生层还会检查文件描述符的 `O_DIRECT` 标志并回报给界面；如果打开时没有启用绕过缓存，或原生检查没有看到 `O_DIRECT`，界面都会提示结果可能受缓存影响。注意，即使成功设置了 `O_DIRECT`，设备自身缓存、USB 桥接和文件系统行为仍会影响数值。
- **并发方式**：原生引擎用同步 `pread` / `pwrite`，以 `队列深度 × 线程数` 个工作线程实现并发；最大请求并发数为 512（`RND4K Q32T16`）。如果系统限制线程创建，会使用实际创建的线程继续并显示警告，因此此时结果不等同于所选配置的完整并发。它不调用 DiskSpd，也没有使用 io_uring。
- **生命周期**：点击“停止测速”、应用退到后台或窗口销毁时会请求取消；清理在原生任务终止后进行，运行中不 unlink 测试文件。运行中按返回会提示先停止，而不是直接离开。正在进行的阻塞式文件 I/O 可能无法立即中断，界面会先显示“正在停止…”，任务结束后才恢复可用。测速期间请保持应用在前台。
- **互斥**：测速运行或启动期间不能离开测速页、切换 SMART 读取或开始新的测速；SMART 会话保持或读取期间不能进入测速。测速正在运行、启动/停止中或清理未完成时，导航切换也会被拦截并提示。
- **外接盘弹出**：写入和清理期间不要在系统文件管理器中弹出或拔出外接盘。文件被打开时系统可能报告“设备忙”并拒绝卸载（文件管理器的卸载失败可以包含设备繁忙错误），但这是系统行为而不是普通应用可强制执行的锁；系统强制弹出、物理拔盘、断电或异常退出仍可能导致测速失败。请等待界面显示测速完成且清理警告消失后再安全弹出；如果设备已被强制移除，请重新插拔后再继续操作。强制移除可能使临时文件来不及删除；此时应等重新连接后依据清理警告处理，不能把“测试数值已显示”当作清理完成。
- **清理阶段的可见状态与互锁**：原生最终化的 `cleanup` 阶段由界面直接显示；原生任务已结束后，ArkTS 仍可能异步删除临时文件或将其移入回收站，此时 `BenchmarkService` 继续报告忙碌，界面显示“正在清理临时文件，请勿弹出/拔出”，并暂时锁定开始新测速、进入 SMART 读取及离开测速页。ArkTS 会保留文件句柄到原生与 ArkTS 两阶段清理全部尝试完成后再关闭，使“清理中”尽量持续表现为卷被占用。终态清理已从 UI 快照中的同步 `unlink` 改为异步执行，避免慢速外接卷卡住界面、使清理阶段没有可见提示。清理结束或转为需要用户处理的清理警告后，才解除清理状态；有清理警告时不会显示“测速完成”。该互锁只约束应用自身操作，不能阻止系统强制弹出。

本功能的测试方法参考 [CrystalDiskMark](https://github.com/hiyohiyo/CrystalDiskMark)（MIT，Copyright (c) 2007-2026 hiyohiyo）的公开源码与文档，但原生引擎为本 fork 独立实现，不包含 CrystalDiskMark 或 DiskSpd 的二进制或源代码。跨平台 I/O 提交方式和文件系统差异意味着数值不应与 Windows 版直接等同。

## 数据安全：先选择并安全弹出目标组，再读取 SMART

在 HarmonyOS 上，普通应用读取 USB 外接盘的 SMART 需要调用 `usbManager.claimInterface(..., force=true)` 独占 Mass Storage 接口。这个调用会强制解绑内核的 `usb-storage` 驱动；如果在卷仍挂载、仍有文件系统缓存或写入时这样做，系统来不及正常落盘，可能损坏 NTFS/exFAT 等文件系统的元数据。

VeloDisk 支持多块外接盘，并在读取前让用户选择目标 USB 型号组：

- `volumeManager.getExternalDiskInfos()` 提供物理盘 ID、所属卷以及 USB 厂商/产品 ID；`usbManager.getDevices()` 提供 USB 设备的同一组厂商/产品 ID，但没有向普通应用公开 `diskId` 与 USB `busNum/devAddress` 的直接映射。
- 因此以 `vendorId:productId` 为一组：同型号的多个盘、以及同一接口后的多 LUN 硬盘盒，都作为不可拆分的组处理。勾选组内所有盘的所有卷都必须先未挂载；未勾选的组可以保持挂载，不参加门控、扫描和接管。
- 同一型号组无法再细分到某一块单盘。如果两个同型号盘中一个仍挂载，界面不会猜测要 claim 哪一个 USB 设备，而是拒绝读取。要读取同型号中的任意一块，需要把该型号组全部安全弹出，或只保留要读的盘连接。
- 安全弹出后，系统可能不再返回该组的物理盘/卷信息。此时门控以“该组当前没有任何仍挂载的卷被报告”为准；Worker 仍按之前选择的 `vendorId:productId` key 遍历仍被 USB 服务枚举的设备。若任一相关 API 调用失败，或存在无法归类的仍挂载外接卷，应用会拒绝读取而不是猜测。
- 当**所有**报告的外接卷都已经未挂载时，系统可能已经移除物理盘和卷记录，但仍保留 USB 设备。此场景下分组器会保留仍被 `usbManager` 枚举的 USB 型号组，供用户选择；只要还有任一外接卷处于挂载/检查/弹出状态，不会生成这种仅凭 USB 设备的分组，以免把仍挂载的磁盘误当成已弹出。这个回退逻辑更适合“先弹出、后选择”的场景，常规推荐仍是先选目标组、再弹出所选组。

当前读取流程采用普通应用可执行的保守方案（“先选择组、安全弹出、后接管”）：

1. 点击“读取硬盘”后，先调用 `UsbReadScope.listGroups()`，按 USB 型号组显示选择框。每个组标明是否还有卷挂载；默认勾选全部，用户可取消不想读取的组。确认选择后只对该组调用 `UsbReadScope.checkReady(selectedGroups)`。只要所选组中仍有卷处于已挂载、检查中或正在弹出状态，就显示“请先安全弹出所选磁盘组”的提示；未勾选的组不要求弹出。应用没有安全弹出系统卷的公开 API，需要用户在系统文件管理器中自行安全弹出所选组，再回来点击“重新检查”。
2. 点击“确认读取”并取得 USB 授权后，在启动 Worker、调用任何强制接管之前**再检查一次**。此时所选组仍未全部未挂载、状态无法确认或 API 出错，都会取消读取，不进入 Worker。`preparePermissions(selectedGroups)` 只请求所选型号组的 USB 权限，Worker 也只收到所选型号组 key。
3. `UsbDiskProbe.scan(settings, selectedGroups)` 只遍历与所选 `vendorId:productId` 匹配的 USB Mass Storage 设备；`claimInterface(..., force=true)` 也只发生在这些设备上。此时所选组的卷已经未挂载，其他组继续由系统管理。读取结束时先 `releaseInterface` 归还接口，再 `closePipe` 关闭通道；当前原生实现会额外尝试 `USBDEVFS_CONNECT`，失败时尝试 `resetUsbDevice()`，但这些只是 best-effort 的底层恢复尝试，不是 HarmonyOS 对普通应用承诺的重新绑定/挂载 API。界面不把“结束读取”描述为必然重新挂载；如果所选外接盘没有重新出现，请重新插拔。

这套流程移除了旧版“容量看起来空闲就强制卸载已挂载卷”的直接风险路径。原先用于测速目标盘的一秒容量/状态采样（`checkExternalVolumes`）不再用于 SMART 读取门控；它仍用于外接盘测速开始前的尽力检查，不能保证没有并发写入。完整的事故分析、旧流程风险和残余边界见 [DATA-SAFETY-INCIDENT.md](DATA-SAFETY-INCIDENT.md)。

本 fork 为此做了以下处理：

- **完全手动读取，先选择组并确认未挂载**：应用不会在启动、设备变化或定时器触发时自动抢占 USB；读取前必须用户确认读取范围，并且所选 USB 型号组的所有卷均为未挂载状态。确认框会先说明系统缺少挂载态 SMART 接口且应用不会强制卸载已挂载磁盘。正常读取确认框只在所选组的门控通过后出现；读取成功后结果会保留，但所选外接盘在读取期间被应用占用，直到点击“结束读取”才归还接口。
- 读取失败时不再调用 `setConfiguration()` / `setInterface()` 重置 USB 设备。
- 一次读取的 INQUIRY、Identify、SMART 都在同一个 USB 会话内完成；成功后会话保持不变，直到点击“结束读取”或窗口/Ability 真正销毁才统一释放。最小化/退到后台不再释放 USB 会话。ATA 变体不再反复重新打开接口，NVMe 仅尝试 USB vendor 对应的桥接协议。
- **结束读取归还接口，不保证自动重挂载**：不再提供可关闭的“自动重连”开关，旧 `autoReconnect` 偏好不再生效。每次关闭会话先 `releaseInterface`，再执行底层 `USBDEVFS_DISCONNECT` / `USBDEVFS_CONNECT`（保持 pipe 打开）best-effort 尝试，最后 `closePipe`；若 ioctl 失败会尝试 `usbManager.resetUsbDevice()`。这些步骤只提高系统重新识别设备的概率；`releaseInterface` 的官方语义是归还接口，当前没有公开 API 能保证重新绑定驱动或重新挂载卷。界面统一使用“归还接口”，并提示未自动恢复时重新插拔，不再声称一定“重新挂载成功”。
- **USB 授权在主线程请求**：`usbManager.requestRight()` 需要显示系统授权弹窗，因此必须在 UI 线程调用；若在 Worker 中调用，弹窗不可达时 Promise 可能永久不返回，表现为点击读取后一直转圈。现在主线程只对所选 USB 型号组中的大容量存储设备请求授权，Worker 只用 `hasRight()` 复核，不再调用 `requestRight()`。
- **USB 操作在 Worker 线程中执行**：同步的 `claimInterface` / bulk transfer 不再阻塞 UI 主线程。读取期间顶部工具栏显示当前阶段和“停止读取”按钮；读取成功后，Worker 继续保持 USB 会话，顶部工具栏显示常驻的“结束读取”按钮和独占提示。点击“结束读取”后 Worker 才会关闭会话并归还接口；是否自动挂载由系统决定。保持会话期间“读取硬盘”按钮不可用，避免并发占用。
- 首次 NVMe 读取若返回临时的 Identify Controller 错误，会先在短等待后重试；整轮扫描失败且错误来自 NVMe 命令时，主线程会自动重新申请权限、重新枚举设备并再读取一次，以复现此前“手动读第二次能成功”的流程。
- Worker 进入扫描前会先发送启动回执；20 秒内没有收到回执时，主线程会终止该 Worker 并恢复界面，避免无限转圈。收到回执后若 USB 调用耗时较长，会显示慢速提示，不会自动截断调用，以免把已占用的 USB 接口留在异常状态。
- 窗口或 Ability 真正销毁时会设置取消标志，让 Worker 关闭会话并重连；最小化/退到后台不会触发释放，避免把接口误还给系统。

目前没有公开的 HarmonyOS API 能在保持卷挂载的同时读取 USB-NVMe 的 SMART。要完全避免临时卸载，需要使用系统级接口，或先安全卸载该盘再读取；这是上游 DiskInfo 所采用 USB 透传方案本身的限制。

## 开发版 0.9.0（当前）

- 版本名固定为 0.9.0，不再随每次开发修改递增；上线时才改为 1.0.0。versionCode 为 1006002，用于安装版本排序；新的 bundleName 使本开发版与旧 DiskInfo NVMe 并存安装。
- **测速设备下拉栏**：下拉列表列出“本机存储（应用目录）”以及 `volumeManager.getExternalVolumeInfos()` 返回的所有已挂载外接存储卷；通过“刷新”按钮可在插拔设备后重新枚举，选择结果会持久化。2in1/PC 使用自动识别的根目录；当前发行包仅支持 2in1，其他设备形态不在支持范围。
- **测速失败修复**：1.6.1 的 `could not write test file: No such file or directory (2)` 来自任务启动后立刻删除临时文件——外部/FUSE 卷上对已 unlink 的文件继续 `pwrite` 会报 ENOENT。现在任务运行期间保留目录项，任务终止后才清理；这同时避免了启动阶段的填充失败。
- **结果实时刷新**：结果行的 `ForEach` key 原先只有“测试项+序号”，ArkUI 复用旧行导致原生结果不显示。现在 key 包含读写有效状态、MB/s、IOPS、延迟；每完成一次正式 run，原生记录的最好成绩会立即写入对应行。
- **配置下拉不刷新**：配置、大小、次数三行原先由带值参数的 `@Builder` 构建，参数变化时 Select 不更新；现在直接读取 `snapshot`，切换后选中项和左侧说明同步变化。
- **临时文件清理**：终态清理会依次尝试打开路径、`FileUri` 候选路径和原始文档 URI 的 `unlink`，再尝试回收站；如果外接卷仍拒绝删除，会保留手动删除路径。
- **4K 结果虚高**：原生层现在会尝试用真实路径以 `O_DIRECT` 重新打开测试文件（`OpenMode.UNCACHE` 不保证把 `O_DIRECT` 暴露给 `fcntl`）；成功时绕过页缓存，失败才回退到传入的文件描述符并显示“无法启用直接 I/O”的警告。`4K Q32T1` 这类内部存储缓存命中不会再被当成真实磁盘性能。
- **结果表头**：移除“测试项 / 读取 / 写入”的重复表头行，每行的“读取 / 写入 MB/s”标签继续保留；导出报告中的表格列标题不受影响。
- **外接性能提示**：选择外接存储时在目标卡片显示提示，并写入测速报告的注意事项：外接盘成绩受硬盘盒桥接、USB/接口速率、文件系统和缓存策略影响，仅供对比参考。
- **清理提示按目标隔离**：临时文件记录当前目标 ID，清理警告只显示当前选中设备的遗留文件；切换到内置存储后不再显示外接盘的旧提示，测速报告也只写入当前目标的清理警告。当前目标遗留文件仍会在选择该外接盘时提示，这是有意保留的。
- **本机测速**：本机目标使用应用自身目录（`context.filesDir`），直接走同一套原生读写引擎，不需要 Picker 授权；外接卷使用卷根目录的文档 URI，并尝试 `/storage/External/<uuid>`、`/mnt/data/external/<uuid>` 路径候选。
- 1.6.1 的“首次开始测速弹出根目录选择器”行为已被设备下拉列表取代，`startBenchmark()` 不再调用 `DocumentViewPicker`。旧的文件夹选择代码仍保留在服务中作为未使用的后备实现，UI 不再触发。
- 旧的 1.6.1（`com.example.diskinfonvme`，versionCode 1006001）不再作为覆盖安装目标；VeloDisk 的 `com.damncabbage.velodisk` 需要新的签名 Profile，首次安装前不必卸载旧应用，但需确认签名配置对应新包名。

## 1.6.1 修复与行为变化（历史）

- **测速临时文件路径**：此前 `DocumentViewPicker` 返回的目录 URI 被直接拼接文件名交给 `fs.open(..., CREATE)`，在外接盘上会报 `13900002 No such file or directory`。现在改用 `fileUri.FileUri(uri).path` 转出的路径，并依次尝试 `/storage/External/<id>/...`、`/mnt/data/external/<id>/...` 和原始 URI；临时文件、释放和回收站仍以实际打开的候选路径为准。
- **测速目录**：页面打开时通过 `volumeManager.getExternalVolumeInfos()` 自动定位已挂载外接卷的根目录，恢复使用 `file://docs/storage/External/<uuid>` 及 `FileUri` 转换后的候选路径。`DocumentViewPicker` 和目录权限持久化代码仍保留为未启用的后备实现，但当前 2in1/PC 的自动目标流程不会触发选择器。当前发行包仅支持 2in1。
- 历史上曾为文件夹授权声明 `ohos.permission.FILE_ACCESS_PERSIST` 和 `ohos.permission.GET_STORAGE_VOLUME_INFO`；当前没有启用的文件夹持久化授权功能，因此发行包已移除未使用的 `FILE_ACCESS_PERSIST`，只保留卷枚举所需的 `GET_STORAGE_VOLUME_INFO`（normal，system_grant）。
- **导出**：读取会话保持期间（按钮显示“结束读取”）导出按钮保持可用，健康数据已经在内存中，不再要求先结束读取；只有扫描进行中或确认框打开时禁用。
- **标题栏**：读取/结束读取、导出、诊断、设置所在的按钮行高度适配 56vp 标题栏并垂直居中。
- **最小化**：`EntryAbility.onBackground()` 不再取消 SMART 读取/会话，`Index.onPageHide()` 不再触发生命周期取消；只有窗口/Ability 真正销毁（`onWindowStageDestroy` / `onDestroy`）才释放 USB 接口。最小化时不会再把硬盘还给系统；测速仍会因退到后台而取消，因为其 I/O 依赖前台运行和可见进度。
- **系统“非安全移除”提示（旧版本行为）**：早期构建在卷仍挂载时直接用 `claimInterface(..., force=true)` 抢占接口，因此系统可能弹出“外接存储设备已移除 / 未安全移除”。当前流程要求先安全弹出所选组的所有卷再接管，所以不会再通过这一调用卸载已挂载文件系统；系统仍可能显示 USB 设备移除提示，当前确认框会说明已先安全弹出，不代表正在写入或数据已损坏。该提示无法由普通应用完全屏蔽。

## 环境

- HarmonyOS API 26 及以上（`compatibleSdkVersion 26.0.0`）
- DevEco Studio（支持 API 26）或 HarmonyOS Command Line Tools
- SMART 解析核心为 C++，通过 NAPI 接入；USB 传输（含 NVMe 桥接）由 ArkTS 实现

## 构建

1. 复制 `build-profile.json5.sample` 为 `build-profile.json5`，在 DevEco Studio 中配置签名（或使用命令行签名）。
2. 也可以在命令行执行：

```sh
ohpm install --all
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

如果修改了 `entry/src/main/cpp` 下的 native 代码，但增量构建后运行时报 `native 模块缺少 ...` 或 `xxx is not a function`，请先清理构建缓存：在 DevEco Studio 中执行 Build > Clean Project；仍不行时关闭工程，删除 `entry/build`、`entry/.cxx` 和项目根目录的 `.hvigor`，再重新打开并构建。旧版 `libdiskinfo.so` 被增量打包会覆盖新编译的 native 库。

### 上架包构建

发布到 AppGallery 时，除了使用 Release 证书和 Release Profile，还必须同时满足：

- 在 DevEco Studio 选择 **Release** 构建模式；
- 本地 `build-profile.json5` 的产品 `buildOption.debuggable` 设为 `false`（设为 `true` 会在包内写入 `"debug": true`）；
- 使用 **Build → Build Hap(s)/APP(s) → Build APP(s)** 生成 `build/outputs/default/*.app`。

只配置发布签名并不意味着包内调试标记已经关闭；AGC 会直接检查包内 `module.json` 的 `buildMode` 和 `debug` 字段。

未配置签名时会生成：

```text
entry/build/default/outputs/default/entry-default-unsigned.hap
```

## 签名与安装

HarmonyOS PC 只接受华为开发者证书签名的 HAP。SDK 自带的 OpenHarmony 测试证书（`OpenHarmony.p12`）签出的包在零售鸿蒙 PC 上会报：

```text
fail to verify pkcs7 file.
```

请使用 DevEco Studio 的自动签名，或使用自己的华为开发者证书与 profile 对 HAP 签名后再安装。`build-profile.json5` 已被 `.gitignore` 忽略，不要提交签名口令和证书路径。

### 包名变更后的签名配置

VeloDisk 使用新包名 `com.damncabbage.velodisk`。此前为旧包名 `com.example.diskinfonvme` 生成的 `.p7b` Profile 不能继续使用；如果出现 `00303074 Configuration Error: The bundleName ... does not match ... SigningConfigs`，按以下步骤重新生成：

1. 打开 DevEco Studio 的 `File > Project Structure > Signing Configs`，选择 `default`。
2. 取消再重新勾选 **Automatically generate signature**（或删除旧的签名配置后重新自动生成），并登录华为开发者账号；DevEco 会按 `app.json5` 中的新包名生成新的证书与调试 Profile。
3. 如使用手动签名，请为 `com.damncabbage.velodisk` 重新申请/生成 Profile 和证书，再写回 Signing Configs。
4. 不要把包名改回旧值来迁就旧 Profile；也不要复用旧 Profile 或手动改它的 bundleName。

## 离线测试

需要支持 `--experimental-transform-types` 的 Node.js（Node 24 已支持）：

```sh
node tests/nvme-protocol/run.mjs
node tests/report/run.mjs
node tests/benchmark-path/run.mjs
node tests/disk-activity/run.mjs
node tests/read-groups/run.mjs
```

`nvme-protocol` 测试会从 `UsbNvmeTransport.ets` 等源文件生成临时 TypeScript 文件，再用模拟的 USB BOT 设备检查桥接芯片 CDB 字节、NVMe 命令字段、JMS583 三阶段响应、Identify 重试和 512 字节回退、机械盘回退、并行扫描、按所选型号组过滤扫描与释放顺序；`report` 检查序列号半隐藏、报告序列化等；`disk-activity` 使用模拟卷信息检查容量变化、卷状态和 API 失败分支；`read-groups` 检查同型号分组、未选组保持挂载、组内任一已挂载卷拒绝、组消失后的门控以及无法归类卷的 fail-closed 行为。测试不接触真实硬件。

## 目录

- `entry/` — HarmonyOS 应用（ArkTS UI、页面与组件）
- `entry/src/main/ets/service/UsbAtaTransport.ets` — USB BOT、SCSI、ATA 透传（上游）
- `entry/src/main/ets/service/UsbNvmeTransport.ets` — **新增** USB-NVMe 桥接传输
- `entry/src/main/ets/service/UsbDiskProbe.ets` — **修改** 探测流程，接入 NVMe 分支
- `entry/src/main/ets/service/UsbReadGrouping.ets` — **新增** 按 USB 型号组合并磁盘、所选组门控与状态判定
- `entry/src/main/ets/service/UsbReadScope.ets` — **新增** 读取范围与 USB 型号组选择的门控数据来源
- `entry/src/main/ets/components/ReadScopeDialog.ets` — **新增** 读取范围选择框
- `entry/src/main/ets/service/BenchmarkService.ets` — **新增** 测速文件、状态轮询与清理
- `entry/src/main/ets/pages/BenchmarkPage.ets` — **新增** 测速页面
- `entry/src/main/cpp/` — C++ SMART 解释核心、多线程测速引擎与 NAPI 桥接（新增 `interpretNvme`、`benchmark*`）
- `entry/src/main/resources/rawfile/` — SMART 名称字典与许可全文
- `tests/nvme-protocol/` — **新增** 离线协议测试
- `tests/read-groups/` — **新增** USB 型号组读取范围与扫描过滤测试
- `icon-build/`、`tools/make_icon*.py` — VeloDisk 图标生成脚本与不同尺寸的导出
- `store/icon/` — AppGallery 方形不透明图标（1024 为推荐上传尺寸，216 为备用；由 `tools/make_store_icon.py` 从当前前景/背景层生成）

## 实现参考与许可

- [DiskInfo](https://github.com/IChuJianI/DiskInfo) — 上游 HarmonyOS 应用，MIT。
- [CrystalDiskInfo](https://github.com/hiyohiyo/CrystalDiskInfo) — SMART 解析引擎与 USB-NVMe 透传协议参考，MIT。
- [CrystalDiskMark](https://github.com/hiyohiyo/CrystalDiskMark) — 测速项目、参数与结果聚合方式参考，MIT，Copyright (c) 2007-2026 hiyohiyo；本 fork 未包含其源代码或二进制。
- [smartmontools](https://www.smartmontools.org/) — 用于核对 JMicron/Realtek/ASMedia 的协议行为（GPL-2.0-or-later）；本 fork 未包含其源代码。

本 fork 与上游一样以 MIT 许可证发布，全文见 [LICENSE](LICENSE)。第三方组件、上游与 fork 新增代码的署名见 [VeloDisk_THIRD_PARTY_NOTICES.md](VeloDisk_THIRD_PARTY_NOTICES.md)。

VeloDisk 使用自有的墨靛底色、青紫速度仪表弧与 V 字标记图标；上游 DiskInfo 的名称和图标不用于本项目的发行包。上游作者为李晨（Li Chen）。
