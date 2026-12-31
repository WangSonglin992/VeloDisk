# VeloDisk 开发版 0.9.0 — 验证记录与待真机测试清单

日期：2026-12-30 · 包名 `com.damncabbage.velodisk` · versionName `0.9.0` · versionCode `1006002`

## 1. 已完成的自动化验证

| 检查 | 命令 | 结果 |
|---|---|---|
| ArkTS 编译 | `hvigor assembleHap`（见 README 构建命令） | ✅ `CompileArkTS` 成功 |
| arm64 原生编译 | 同一构建命令中的 `BuildNativeWithCmake` / `BuildNativeWithNinja` | ✅ 成功，`libdiskinfo.so` 已打包 |
| 打包 | 同一构建命令的 `PackageHap` | ✅ 生成未签名 HAP；只有 `SignHap` 因无 `.ohos/config/material` 读取权限失败 |
| NVMe / ATA / HDD 协议测试 | `node tests/nvme-protocol/run.mjs` | ✅ 全部通过 |
| TXT 报告序列化测试 | `node tests/report/run.mjs` | ✅ 通过 |
| 测速路径候选测试 | `node tests/benchmark-path/run.mjs` | ✅ 通过（验证 FileUri 路径优先于原始文档 URI） |
| 外接卷活动与安全接管门控测试 | `node tests/disk-activity/run.mjs` | ✅ 通过（测速活动采样、SMART 严格未挂载门控） |
| USB 型号组选择测试 | `node tests/read-groups/run.mjs` | ✅ 通过（同型号分组、未选组保持挂载、API/状态失败拒绝） |
| 编译/打包 | `hvigor assembleHap` | ✅ ArkTS 与 arm64 原生编译、PackageHap 成功；仅 SignHap 因环境无签名材料失败 |
| HAP 版本与内容 | 检查 `module.json` 与压缩包 | ✅ 0.9.0 / 1006002，含 `ets/modules.abc` 与 `libs/arm64-v8a/libdiskinfo.so`，无签名或私钥文件 |

`tests/nvme-protocol/run.mjs` 当前覆盖：

- JMicron / Realtek / ASMedia NVMe 桥接命令与回退；
- INQUIRY、ATA-12 与 ATA-16 的 IDENTIFY / SMART / READ THRESHOLDS CDB 字节；
- ATA16 LBA 字节序修复（生产 CDB 必须等于 SAT 规范的 `00 01 00 4F 00 C2`）；
- 仅支持 ATA16 的桥接器能发现机械盘；
- 机械盘按需探测 LUN（LUN 0 成功时不查询 LUN 1）、ATA12 设备值回退、VPD B1 旋转速率、解释器调用；
- 声明为 “NVMe” 但 NVMe 协议无响应的 USB-SATA 桥接器回退到 ATA 并发现硬盘；
- 休眠盘 NOT READY 单次设备级等待与轮询恢复；
- 两块 USB 机械盘并行探测，以及非磁盘 LUN 不发送 ATA/NVMe 探测命令；
- 结束读取的 `releaseInterface → rebind → closePipe` 顺序与失败重置兜底。
- 外接卷活动检查（容量/状态变化、仅检查指定测速目标、API 不可用与目标消失），SMART 旧版全体未挂载门控，以及新款按 USB 型号组选择测试（分组、组内状态、未选组、API 与无法归类卷）。

`tests/report/run.mjs` 当前覆盖：BOM + CRLF、CJK 宽度对齐、表格与标题输出、文件名非法字符与 Windows 保留名清理、本地时间戳、空区段不产生残留表头。

**无法在本环境验证的部分：**

- 未签名/无匹配 Profile 的 HAP 无法安装（`bm install` 报 `code:9568320 no signature file`；使用 SDK 自带 OpenHarmony 测试签名后报 `code:9568257 fail to verify pkcs7 file`）。
- 当前进程读不到 `/storage/Users/currentUser/.ohos/config` 与 `material`（无权限，且没有可用的 DevEco Studio / devecocli 自动签名）。
- 因此 **1.6.0/1.6.1 的新 UI、TXT/PNG 导出、机械盘修复与实机反馈修复均未由本环境做安装后运行验证**；PNG 画布渲染和系统保存选择器是运行时验证重点。1.6.1 针对用户实机截图修复的项目见第 7 节。
- 本环境 `screenCapture=false`、`controlDevice=false`，不能可靠自动化界面截图或点击。

## 2. 如何在 DevEco Studio 中签名并安装

1. 用 DevEco Studio 打开工程根目录，等待同步完成。
2. `File > Project Structure > Signing Configs`，使用自己的华为账号自动签名，或配置已有的 `.p12 / .cer / .p7b`。不要把签名材料提交到仓库。
3. 连接设备并选择设备，执行 Run；或 `Build > Build Hap(s)/APP(s) > Build Hap(s)`。
4. 包名已改为 `com.damncabbage.velodisk`，必须用新的 bundleName 重新生成签名 Profile；旧包名的签名配置不能用于此包。旧版 DiskInfo NVMe 可以保留并存，两者包名不同、数据互不影响；若在同一 bundleName 下更换签名，需先卸载旧包。

命令行签名可用 SDK 的 `hap-sign-tool`，需要与本机 UDID、bundleName 匹配的调试 Profile。

## 3. 机械硬盘（明天）测试步骤

1. 首选 **USB-SATA 硬盘盒/底座**，确认它支持 SAT/SMART 透传，不只是 UAS。
2. 连接后让硬盘转起来（等待 5–10 秒）；打开应用，点“读取硬盘”，确认提示后开始。
3. 预期：磁盘列表出现型号；设备信息有容量、接口、旋转速率（如 7200 RPM，或“HDD · 未报告”），健康页出现 KPI 与 SMART 属性表。
4. 若机械盘显示“设备未就绪”：应用会在设备层等待并轮询最多约 9 秒；超时后不会再自动重跑整轮扫描，请等待几秒后手动再点一次“读取硬盘”。
5. 健康状态可能是“未知”：这表示硬盘盒没有返回 READ THRESHOLDS；页面应显示“未能读取 SMART 阈值…”提示，SMART 属性仍应列出。
6. 机械盘 KPI 应显示“状况指数”并带“估算”，不是“剩余寿命”。
7. 点健康页的机械盘提示“去测速”，确认提示建议 Default；用 Default 跑一次，结果可导出 TXT/PNG。
8. 诊断页记录失败时的 `ATA16/0xA0: ATA 命令 0xB0 失败`、sense 码等，可用于判断桥接器限制。

**内置机械硬盘 / 内置 SATA：当前不支持 SMART 读取**（应用只扫描 USB 外接盘；API 26 没有公开的内部磁盘 SMART/温度接口）。测速页仍可对内置存储的文件夹做 I/O 测速。

## 4. 导出功能测试

健康页：
1. 读取任意磁盘成功后，顶部操作栏出现“导出”。
2. 打开导出面板，分别选 TXT 与 PNG，点“保存文件”，在系统保存面板确认位置。
3. 检查成功提示；取消系统面板应直接关闭面板、不产生文件。
4. 打开 TXT：应为 UTF-8 BOM + CRLF；分别验证导出面板“隐藏部分序列号”开启时只显示前半段、关闭时显示完整序列号；检查十进制/十六进制与温标设置。
5. 打开 PNG：白底，标题、真实应用图标、KPI、设备信息、SMART 表格完整，中文可读；长表不应裁切，底部有生成信息。

测速页：
1. 完成或取消一次有结果的测试后，结果卡片出现“导出报告”。
2. 导出 TXT/PNG，检查 MB/s、IOPS、延迟与警告/清理提示。
3. 运行中不应显示可用导出按钮。

如果 PNG 在某设备上失败，记录导出面板中的错误信息；TXT 可独立验证保存链路。PNG 使用 `OffscreenCanvas` + `ImagePacker.packToFile`，不依赖页面截图。

## 5. UI 风格测试

在“设置 → 外观”：

- 切换 Studio / Aurora / Midnight（内部键仍为 classic / crystal / nocturne），应立即改变颜色、圆角、卡片表面；关闭并重开应用后保持选择。
- 分别切换 跟随系统 / 浅色 / 深色，检查三种风格都能读清；Nocturne 在浅色模式下是 Daylight lab，在深色模式下是深色仪表。
- 强调色仅在 Classic 生效；Crystal 使用冰蓝，Nocturne 使用绿色。
- 检查概览、设备、性能、设置、诊断、关于和导出面板全部跟随；侧边栏/标题栏/返回按钮正常。默认强调色为 Velo Violet (`#6D5BFF`)。
- 平板窗口 ≥840vp 应出现侧边栏；窄窗口/手机仍为底部页签。手机布局后续接入手机时再单独调优。
- 已知：Nocturne 设计稿中的 24px 背景网格未在 1.6.0 绘制；其余令牌已落地。

### 标题栏操作与测速页

- 主界面内容区不应再出现“测速 / 读取硬盘 / 导出”的整行工具栏；顶部标题栏从右到左应能看到读取按钮、导出（硬盘页）、诊断和设置图标。侧边栏（PC/平板宽窗口）出现与首页/硬盘并列的“测速”子栏。
- 在硬盘页点“读取硬盘”，确认提示后按钮应显示“停止读取”；读取成功并保持 USB 会话后，同一个按钮位置应变为“结束读取”；点击结束后恢复“读取硬盘”。短窗口使用标题栏图标入口，不再占用内容区。
- 测速结果应显示为 CrystalDiskMark 风格的横向柱：每个测试项一行，Read/Write 两个柱形（或手机窄宽度下上下排列），柱长以本次运行的最高吞吐为 100% 缩放，数值使用等宽字体；鼠标悬停/浅色深色模式与三种风格下柱色应可区分。空结果/运行中不显示可导出的结果。
- 测速页左侧/顶部是否出现 Benchmark 子栏取决于外壳：PC/平板宽窗口在左侧栏，手机窄窗口在标题栏图标。

## 6. 其他已知限制

- 仅支持 USB BOT 与 SAT/SMART 透传；UAS-only 硬盘盒不适用。
- 当前只扫描 LUN 0/1，每个 USB 设备保留第一个可用磁盘；多盘位硬盘盒只显示第一个。
- USB 读取前先在范围选择框中选择 USB 型号组，并在系统文件管理器中安全弹出所选组；只有所选组报告的卷未挂载，应用才占用对应接口，直到手动结束读取才归还。未选组可以保持挂载。普通应用无法自行执行系统安全弹出；测速与 SMART 读取互斥。
- 开发环境仍无法自动签名，这是最终交付中唯一没有完成的构建步骤。

## 7. 1.6.1 针对实机截图的修复

- **测速失败（13900002 No such file or directory）**：原实现把 `file://docs/storage/External/...` 目录 URI 直接拼临时文件名传给 `fs.open(CREATE)`。现在先用 `FileUri(uri).path`，并追加 `/storage/External/<id>/...`、`/mnt/data/external/<id>/...` 候选路径，最后才尝试原始 URI；文件创建成功后使用实际打开的路径交给原生清理。请重新测试“开始测速”。
- **自动目录**：页面打开会尝试通过 `volumeManager.getExternalVolumeInfos()` 自动定位已挂载外接盘根目录；首次点击开始时系统选择器会定位到该根目录，确认一次后保存持久化权限，以后自动复用。若系统不返回卷信息或持久化失败，仍可通过“更换文件夹”手动授权；这是公共 API 的授权限制。
- **导出按钮灰色**：会话保持期间（“结束读取”显示时）导出已恢复可用；只有扫描中或确认框打开时禁用。
- **顶部按钮行靠上**：自定义标题栏操作行已设置 `height('100%')` 并垂直居中，对应 56vp 标题栏。
- **最小化导致弹出硬盘**：`EntryAbility.onBackground` 不再取消扫描/会话，`Index.onPageHide` 不再取消；窗口/Ability 真正销毁时才释放 USB 接口。测速仍在退后台时取消。
- **系统“外接存储设备已移除/未安全移除”通知（旧版本行为）**：当时由 `claimInterface(force=true)` 在卷仍挂载时接管接口，因此可能触发该通知。当前流程要求先选择 USB 型号组并安全弹出所选组的所有卷，不再借该调用卸载已挂载文件系统；系统仍可能显示 USB 设备移除提示，确认框已更新说明。普通应用仍没有安全弹出卷的公开 API，只能提示用户操作并重新检查。

## 8. 开发版 0.9.0（当前）——设备下拉与测速失败二次修复

- 版本策略改为开发期固定 `versionName 0.9.0`；不再为每次修改递增 versionName，正式上线才改为 `1.0.0`。versionCode 改为 `1006002`，高于旧 1.6.1 开发包的 `1006001`，可直接覆盖安装，无需卸载。
- **测速页选择设备**：不再弹出文件管理器。下拉栏包含“本机存储（应用目录）”和所有已挂载外接存储卷（`volumeManager.getExternalVolumeInfos()`），可刷新，并保存上次选择。本机目标直接使用 `context.filesDir`；外接目标使用 `file://docs/storage/External/<uuid>` 并回退 `/storage/External/<uuid>`、`/mnt/data/external/<uuid>`。
- **测速失败**：1.6.1 的 `could not write test file: No such file or directory (2)` 与启动后立即 unlink 临时文件一致：原生填充线程在外部/FUSE 卷上对已 unlink 文件继续 `pwrite` 会得到 ENOENT。现在任务运行期间保留目录项，由原生 `PathCleanup` 与终态 ArkTS 清理在任务结束后删除；取消时也不再立即 unlink。
- **结果不显示、无法实时刷新**：原生 `benchmarkStatus.results` 在每个正式 run 后已有数据，但结果 `ForEach` 的 key 只有测试项名和序号，行被复用；现在 key 包含读写 `valid / MB/s / IOPS / latency`，首个正式 run 完成即可看到成绩，后续 run 刷新最好成绩。
- **测速配置下拉选中项不更新**：Select 现在在 settingsCard 中直接读取 `snapshot`；配置描述与 Select 显示值同步变化。大小和次数行同样修复。
- **外接盘临时文件清理**：清理会尝试多个路径候选及原始文档 URI 的 `unlink`，再尝试回收站；若系统继续拒绝则显示手动删除路径。
- **4K 随机成绩异常高**：原生 `benchmarkStart` 新增 `openPath` 参数，优先 `open(path, O_RDWR|O_DIRECT)`；成功时 `directIo=true`，失败才回退到 ArkTS 打开的描述符并显示缓存警告。请复测内置 `RND4K Q32T1` 应回到合理范围，不应再出现 12 GB/s、3M IOPS、8.8 µs 这类缓存成绩。
- **重复表头**：测速结果中“测试项 / 读取 / 写入”整行表头已删除；每行的读写标签和数值保留。
- **外接性能提示**：目标卡片在选中外接存储时显示提示；测速报告（TXT/PNG）也包含同一提示。
- **清理警告不再串目标**：清理警告按目标 ID 过滤；切到内置存储后不显示外接盘遗留文件警告，报告只包含当前目标的清理警告。
- **验证重点**：在有外接 U 盘/硬盘时打开测速页，确认下拉栏出现两个设备；选择本机后开始测速应有完整结果；选择外接卷后应直接开始，不再出现文件管理器；失败时错误文本应为系统错误码而非“没有文件或目录”的填充错误。测试完成后检查根目录没有 `VeloDiskBench-*.tmp` 遗留。
- 说明：本机目标是应用文件目录，不是内部存储根目录（普通应用没有内部存储根目录的公共写权限）。外接卷根目录的写权限由系统卷挂载策略决定；如果某个设备拒绝根目录创建，本版会报错而不会自动弹出文件管理器。本环境无法验证该设备权限。

## 9. VeloDisk 品牌与界面重设计（当前）

- **产品身份**：应用名、启动页与关于页统一为 **VeloDisk**，包名 `com.damncabbage.velodisk`，vendor `damncabbage`；开发者联系邮箱 `damncabbage@163.com`。版本继续固定为 `0.9.0 / 1006002`，正式发布时统一改为 `1.0.0`。
- **原创新图标**：墨靛底色 + 青紫速度仪表弧 + V 字标记，已替换 AppScope、entry 的 background / foreground / startIcon 以及应用市场 400px 图标。旧 DiskInfo 硬盘图标与旧界面截图已从当前素材目录移除；`icon-build` 预览已按新图标重建。
- **新的信息架构**：平板/PC 外壳的 280vp 硬盘列表侧栏改为 88vp 窄图标导航轨（品牌图标、概览/设备/性能、底部关于），不再在侧栏内嵌硬盘列表。首页改为品牌 Hero、我的设备概览、空状态、三张功能卡和本地隐私提示，移除旧“使用步骤”布局。
- **About / 开源与致谢**：About 页显示 VeloDisk 版本、开发者、`damncabbage@163.com`、新 bundleName。独立的开源许可/致谢区新增置顶致谢卡，项目清单列出 VeloDisk、CrystalDiskInfo、CrystalDiskMark，以及**华为应用市场已上架的 DiskInfo（李晨 / Li Chen，`com.52wfun.diskinfo`）**；同时明确 VeloDisk 与这些项目无官方关联。许可和第三方声明文件已改名为 `VeloDisk_LICENSE.txt`、`VeloDisk_THIRD_PARTY_NOTICES.md`，应用内查看器读取新文件。
- **界面风格命名**：Classic → Studio，Crystal → Aurora，Nocturne → Midnight；默认 Velo Violet 强调色，内部键保持不变以兼容已保存设置。
- **报告与文件名**：健康报告、测速报告、默认文件名、报告页脚及测速临时文件前缀均改为 VeloDisk / `VeloDiskBench-*.tmp`。
- **验证结果**：ArkTS 编译、arm64 原生编译与 PackageHap 成功；本环境仍只在 SignHap 因无签名材料失败。NVMe/ATA/HDD 协议、TXT 报告、测速路径候选测试全部通过。
- **真机复测重点**：重新用 DevEco 为新 bundleName 签名后，确认桌面应用名与图标、启动图标、概览 Hero、88vp 图标导航轨、About/致谢页、默认 Velo 强调色和导出文件名；其余此前已通过的 SMART、测速、导出功能按第 3–5 节回归。Superdesign 新项目、图标 Brand Asset 与设计系统已建立，但团队 AI 额度不足，未生成 AI 设计稿；UI 直接按 `.superdesign/velodisk-design-system.md` 在 ArkUI 中实现。

## 10. 读取硬盘警告改版与签名配置报错（当前）

- **读取确认弹窗**：原 `PromptAction.showDialog` 的单段纯文本替换为自定义 `ReadWarningDialog`。当前先由 `ReadScopeDialog` 选择 USB 型号组；正常读取确认弹窗只在所选组的卷门控通过后显示。内容分为标题与副标题、独立的原因卡片、三条编号说明（先安全弹出所选组 / 只有所选组未挂载才接管接口 / 读取结束后重新连接所选硬盘）以及系统 USB 移除提示区；最后一条使用红色标题和红色浅底强调。`确认读取` 按钮为红底 `#D93025`、白字、加粗，`取消` 为中性按钮。六种语言的文案键已补齐，旧的 `read_warning_message` 已移除。
- **签名报错 `00303074`**：`build-profile.json5` 中仍指向旧 `com.example.diskinfonvme` 生成的调试 Profile；这与应用代码无关。需要按 README 的“包名变更后的签名配置”步骤在 DevEco 中重新自动生成签名，或为新包名重新申请手动 Profile。重新生成后请确认 `SigningConfigs` 对应 `com.damncabbage.velodisk`。
- **验证结果**：ArkTS 编译、arm64 原生与 PackageHap 成功；本环境仍只缺可用的签名材料，因此弹窗的真机视觉效果与点击流程需重新签名后复测。

## 11. 功能卡等高、系统原因说明与风格快捷切换（当前）

- **概览功能卡等高**：三张能力卡统一为 176vp 固定高度，说明文字最多三行；不再因第一张只有一行而比后两张矮。GridRow 断点布局保持不变，窄屏改为纵向堆叠时每张仍同高。
- **读取警告补充原因**：弹窗标题下方新增强调色“原因”卡，明确说明当前 HarmonyOS 没有提供在保持挂载时读取外接盘 SMART 的公开接口，因此 VeloDisk 只能临时独占 USB 接口；同时加粗强调“这是系统限制，不是软件故障或读取异常”。六种语言均已补齐 `read_warning_reason_title` / `read_warning_reason_body` / `read_warning_reason_emphasis`。
- **三套界面切换**：概览页新增 Studio / Aurora / Midnight 紧凑切换条，选中项实时更新至 VeloDisk 设计令牌并使用对应强调色；选择会通过 `SettingsService` 持久化，设置页的详细预览同步生效。旧的 Classic / Crystal / Nocturne 内部键继续保留以兼容已有配置。
- **验证结果**：ArkTS、arm64 原生与 PackageHap 通过，五组离线测试通过；仍需真机签名复测概览页卡片等高、三套风格切换外观、选择框与警告弹窗排版。

## 12. 机械硬盘结束读取后的接口归还与重挂载边界（当前）

- **平台语义（重要）**：`releaseInterface` 的官方语义是把应用注册的接口使用权归还 USB 服务，官方文档没有承诺内核 `usb-storage` 会自动重新绑定或卷会自动重新挂载。普通应用没有公开 API 可以主动要求系统重挂载指定卷。之前的“结束读取一定重新挂载”表述过强；现在统一称为**归还接口**，若外接盘没有重新出现，提示用户重新插拔。
- **问题定位**：原 `UsbBotSession.close()` 在调用 `usbManager.releaseInterface()` **之前**调用 `rebindUsbInterface()`。Linux usbfs 的 `USBDEVFS_CONNECT` 要求目标接口当前没有 usbfs claim；接口仍被占用时会返回 `EBUSY`，随后即使关闭 pipe，`usb-storage` 也可能留在未绑定状态，表现为 HDD 还能被 VeloDisk 通过 USB 透传读取（SMART 正常），却不出现在文件管理器。当前实现据此先归还接口再尝试重绑。
- **实现中的 best-effort 尝试**：当前顺序为 `releaseInterface` → native `USBDEVFS_DISCONNECT` / `USBDEVFS_CONNECT`（保持 pipe 打开）→ `closePipe`；若 ioctl 未报告成功，再尝试 `usbManager.resetUsbDevice()`。`USBDEVFS` ioctl 和设备重置都不是平台承诺的“重新挂载卷”接口，这些步骤只提高系统重新识别设备的概率，不保证挂载成功，也不能替代重新插拔。
- **反馈**：`ended` 消息仍携带 `remountFailed`，但界面不再把它表述为已确认的“系统未能重新挂载失败”；两种分支都说明接口已归还，请稍候刷新文件管理器，仍看不到时重新插拔。
- **移除风险开关**：`autoReconnect` 设置及“结束读取后自动重连硬盘”开关已移除；旧偏好值不再生效。结束读取始终归还接口，不再因关闭自动重连开关而留下只能由应用访问的磁盘。是否自动恢复挂载由系统决定。
- **回归测试**：`tests/nvme-protocol/release.test.ts` 断言实现中的调用顺序为 `release → rebind → close`；重绑失败时进入 `reset` 再 `close`；重绑和重置都失败时最终返回 false。该测试只验证应用实现顺序，不证明平台会自动重绑或挂载。
- **真机复测**：用已重新签名的包读取外接机械硬盘 SMART，点击“结束读取”后轮询 `volumeManager.getExternalVolumeInfos()`，确认卷是否回到 `state === 2`。若实测不自动恢复，以界面提示“重新插拔”为兜底；此依赖设备内核的 usbfs/存储服务行为，本环境无法代替真机验证。

## 13. 警告弹窗适配与读取性能优化（当前）

- **弹窗滚动**：警告弹窗标题和操作按钮固定在上下两端，只有原因、三条说明与系统提示区域滚动；`Index` 通过根区域尺寸记录窗口高度，按 `max(160, min(420, windowHeight - 250))` 计算滚动区高度，底部按钮始终可见。
- **LUN 延迟探测**：原先无论 LUN 0 是否成功都固定查询 LUN 0/1。现在 LUN 0 是磁盘并读取成功时直接结束该设备，只有需要时才查询 LUN 1，减少一次 USB INQUIRY。
- **只探测真实磁盘**：INQUIRY 结果不是磁盘的 LUN（如光驱、无介质读卡器）不再进入 NVMe/ATA 变体矩阵，避免对非磁盘设备发出大量失败命令。
- **设备级就绪等待**：移除 `ataRead` 内每条命令的 1.5 s + 2.5 s 延时。`tryAta` 在设备层以 9 秒预算轮询 ATA 兼容模式；遇到 NOT READY 时等待一次并重试全部兼容模式，而不是让每条命令、每组模式各自等待。识别成功后 SMART 读取遇到 NOT READY 最多再重试两次。
- **多设备并行**：`UsbDiskProbe.scan` 用 `Promise.all` 并行扫描各 USB 大容量设备，同时保持结果按设备顺序合并；一块休眠盘不再阻塞其他盘的探测时间。取消状态仍会在各探测边界检查。
- **移除重复整轮重扫**：ATA 失败或“设备未就绪”不再触发主线程重启 Worker 并在 1.5 秒后重跑整轮扫描；仅保留 NVMe 瞬态失败的一次重扫。机械盘超时后用户可以手动重试。
- **验证**：新增 `scan.test.ts` 覆盖两盘并行（`maxActiveTransfers >= 2`）、LUN 0 成功后只发一次 INQUIRY、非磁盘设备无 ATA/NVMe 命令、NOT READY 经设备级等待恢复；`release.test.ts`、报告与测速路径测试继续通过。真机上的实际读取耗时仍需签名安装后测量。

## 14. 数据安全事件与“先安全弹出、后读取”流程（当前）

- **背景**：用户报告 4 TB 外接 HDD（NTFS，卷标已隐去）出现根目录 `$I30:$INDEX_ALLOCATION` 索引损坏，Windows 无法挂载。初步分析见根目录 [DATA-SAFETY-INCIDENT.md](DATA-SAFETY-INCIDENT.md)：现有证据不足以确定是软件强制卸载、硬件/链路或既有脏卷，但旧代码确实存在“外接测速创建/删除根目录临时文件后未确保目录元数据落盘，紧接着 SMART 强制卸载”的高风险路径，不能排除应用参与。
- **SMART 改为按所选 USB 型号组的未挂载门控**：最初版本用 `DiskActivityGuard.checkTakeoverReady()` 要求全部外接卷未挂载；多盘需求加入后改为 `UsbReadScope.checkReady(selectedGroups)`，只检查用户选择的 `vendorId:productId` 组。组内任一报告卷为 `state` 1/2/3、API 抛错、无法确认，或存在无法归类的已挂载外接卷时均拒绝（fail closed）。它不比较容量，也不在 SMART 路径中做“看起来空闲”的推断。完整的分组模型与双次检查见第 16 节。
- **两次检查**：`openReadScopeDialog()` 先展示 USB 型号组；用户确认后 `confirmManualScan()` 在显示 `ReadWarningDialog` 前调用所选组门控；未通过时显示“请先安全弹出所选磁盘组”，提供“取消 / 重新检查”，不显示正常读取确认，也不取得 USB 授权。确认读取并取得 USB 授权后，`requestPermissionsAndStart()` 在启动 `UsbScanWorker` 前再检查一次所选组。Worker 只收到所选型号组 key，`preparePermissions` 与 `scan` 都按 key 过滤，未选组不被接管。
- **不卸载已挂载文件系统**：门控通过后仍由原生层执行 `claimInterface(..., force=true)`，但此时所选组的卷已报告未挂载，不再把强制接管当作卸载文件系统的手段；未选组留给系统。结束读取先 `releaseInterface` 归还接口，底层 ioctl/设备重置只是 best-effort 尝试；普通应用没有公开 API 能保证重新绑定驱动或重新挂载卷。界面会提示未自动恢复时重新插拔。应用也无法代替用户调用系统安全弹出：HarmonyOS 当前没有该公开 API，因此只能提示用户先操作系统文件管理器，再点击重新检查。
- **保留外接测速，单独守卫**：外部目标仍在测速设备列表中；开始前运行 `DiskActivityGuard.checkExternalVolumes(target)`，若目标卷容量/状态在一秒观察窗口内变化则设置 `disk_busy` 并拒绝启动。每次外接写入测速弹出风险确认。该检查只服务于测速启动，覆盖范围仍有限：无法识别纯读取、已写但容量未再变化的任务，以及检查后的并发写入，不能当作绝对安全承诺。
- **测速收尾硬化**：原生 `benchmark.cpp` 新增 `cleanup` 阶段，界面在该阶段显示“正在清理临时文件，请勿弹出或拔出”。终态发布前先对写文件描述符执行 `fdatasync`，在句柄仍打开时 `unlink` 测试文件并 `fsync` 父目录，最后才关闭句柄；如果打开句柄时删除失败，会在关闭后先重试一次再发布终态。ArkTS 侧从启动任务到原生与 ArkTS 清理全部完成期间保留自己的 `fs.File` 句柄，最后才由 `closeHeldFile()` 关闭，避免清理阶段出现没有应用句柄的间隙。这样在文件仍被打开时，普通 VFS 卸载通常会因占用返回忙；删除和目录同步的收尾窗口也尽量处于句柄保护下。`PathCleanup` 还会清理异常路径。该做法只能降低竞态概率，属于应用层尽力而为，不能保证 HarmonyOS 一定会拦截系统强制弹出或物理拔盘。
- **测速期间的弹出风险**：写入测试和最后清理可能需要较长时间（机械盘/U 盘更明显）。普通应用没有锁定卷或禁止系统弹出的 API；系统有可能因打开的文件而拒绝安全弹出，也可能在用户确认强制弹出、直接拔盘、断电或任务异常退出时中断。界面风险确认与安全提示已明确要求等待测速完成且无清理警告后再安全弹出，强制移除后要重新插拔再继续。外接盘写入测速仍有残余风险，重要数据盘仍需备份。
- **清理未完成时的互锁**：原生任务终止后，ArkTS 可能还需要异步删除或移动残留临时文件到回收站。此时 `BenchmarkUiState.cleanupPending` 保持为 true，界面显示清理提示并锁定新测速/SMART 入口；只有异步清理结束或转为明确的清理警告后才解除。终态清理现在通过异步 `cleanupTerminalFiles()` 执行，不再在 UI 快照线程里同步 `unlink`；同时“测速完成”提示会在 `cleanupPending` 或清理警告存在时隐藏，避免提前暗示可以弹出。该互锁只约束 VeloDisk 自己的操作，不能阻止系统强制弹出、物理拔盘或断电。
- **界面文案**：读取范围选择框与确认框都改为“所选 USB 型号组”；说明未选组可保持挂载、同型号多盘和多 LUN 作为一组。结束读取统一使用“归还接口”，并提示系统不保证自动恢复挂载、必要时重新插拔。测速安全提示、风险确认和提示中的 SMART 前置条件也改为读取时选中的磁盘组；保留“写入及清理期间不要弹出或拔盘”的说明。系统 USB 移除提示的说明同步改成“已先安全弹出，不会打断正在使用的文件系统”。六种语言资源保持一致。
- **测试**：`tests/disk-activity/run.mjs` 继续覆盖测速用途采样和旧版全体门控；新增 `tests/read-groups/run.mjs` 覆盖同型号分组、不同型号分别选择、选中组内一个卷挂载则拒绝、未选组保持挂载、组消失、基于型号组的 USB 扫描过滤和无卷盘。五组离线测试全部通过；ArkTS、arm64 原生和 PackageHap 通过，仍只有签名受环境限制。
- **尚未真机验证的边界**：`volumeManager.getExternalVolumeInfos()` / `getExternalDiskInfos()` 在真实设备上安全弹出后的返回形式仍需确认（组可能消失，也可能以 `state === 0` 出现）；`vendorId:productId` 分组在手机多盘场景中的表现、从最后一次检查到 Worker/原生层接管之间的竞态、所选组消失后按保存 key 扫描仍枚举 USB 设备的行为都需真机验证。应用无法区分同型号单盘；这是公开 API 缺失 `diskId ↔ USB bus/dev` 映射的限制。签名安装和实际操作未在本环境完成，不能据此宣称已在真机生效。

## 15. 真机反馈后的清理阶段修复（当前）

- **用户反馈**：大部分交互符合预期，但测速完成后的删除临时文件阶段没有当前状态显示；此时系统可以安全移除硬盘，残留测试文件没有被删除。
- **已定位的代码缺口**：原生 `FinishJob` 在 `fdatasync`、`unlink` 和父目录 `fsync` 期间仍沿用上一个测试阶段，没有独立的“清理”状态；ArkTS 的终态清理又在 UI 快照线程内同步调用 `unlinkSync`，慢速外接卷可能卡住界面，清理提示来不及显示。两种等待都可能让用户误以为测速已经结束并开始系统弹出。
- **修复**：原生新增 `cleanup` 阶段并界面显示“正在清理临时文件，请勿弹出或拔出”；原生清理句柄保持到 `unlink` 与父目录 `fsync` 完成，打开时删除失败会在关闭后先重试再发布终态。ArkTS 从启动任务起保留自己的 `fs.File` 句柄，直到异步终态清理完成（包括删除/移入回收站尝试）后才关闭；终态清理改为异步执行，继续用 `cleanupPending` 锁定新测速/SMART 入口；`cleanupPending` 或清理警告存在时隐藏“测速完成”提示。六种语言同步更新。
- **尚不能从代码保证的部分**：如果 HarmonyOS 在应用仍持有打开文件句柄时也允许“安全移除”，普通应用无法阻止系统卸载或物理拔盘，删除仍可能失败并留下临时文件。此时界面会显示清理警告而不是“完成”；恢复接盘后需要按提示删除或重试。若真机确认系统确实不尊重文件占用，应在“保留外接写入测速并接受残余风险”与“禁用外接写入测速”之间做产品决策，或等待平台提供卷锁定/安全卸载 API。
- **待真机复测**：使用新构建的外接空盘测速，在 `cleanup` 阶段观察状态、尝试系统安全弹出（不要强制），再确认完成后原目录无 `VeloDiskBench-*.tmp`；若仍残留，请记录文件名、目录、是否出现清理警告以及是否点过系统安全弹出。本环境无法完成该验证。

## 16. 多外接盘按 USB 型号组选择（当前）

- **需求**：多块外接盘接入时，只读取其中一块或部分盘，并且只安全弹出要参与 SMART 读取的盘，其余盘继续挂载供系统或其他应用使用。
- **公开 API 限制**：`volumeManager.getExternalVolumeInfos()` 提供 `diskId`、卷状态和容量；`getExternalDiskInfos()` 提供物理盘 ID、所属卷、USB 的 `vendorId/productId`；`usbManager.getDevices()` 提供 USB 设备的 `busNum/devAddress` 和同样的 `vendorId/productId`。没有公开字段把某个具体 `diskId` 映射到某个具体 USB bus/dev 地址，因此无法在同型号多盘或多 LUN 硬盘盒之间安全地按单盘选择。
- **分组规则**：按 `vendorId:productId` 把所有匹配的物理盘合并为一组；USB 标识按 16 位无符号归一化，避免平台把产品 ID 以有符号/无符号两种形式上报时分组失败。同型号多盘、同型号 U 盘并存、多 LUN 硬盘盒都整组处理；未选中的组不参与门控、授权、扫描或接管。只有选中组的所有已报告卷 `state === 0`（未挂载）才允许继续；若选中的同型号组中有任一块盘仍挂载，则拒绝，不会按顺序或容量猜测 USB 设备。
- **全盘已弹出后的 USB-only 回退**：若所有报告的外接卷均已未挂载，系统可能不再返回物理盘/卷信息，但 USB 设备仍枚举。此时分组器保留这些仅凭 USB 设备得到的分组，供用户重新选择；只要还有任意外接卷处于挂载/检查/弹出状态，就丢弃 USB-only 分组，避免误把仍挂载的盘当作已弹出。
- **门控细节**：判定逻辑位于 `UsbReadGrouping.checkUsbReadGroupsReady()`：选中 key 已不在新鲜卷列表中的情况视为该组安全弹出后不再上报（仍由保存的型号 key 驱动后续扫描）；若 API 失败，或存在无法归类的已挂载外接卷，则 `checked=false` 并拒绝。未挂载的无法归类卷不阻塞读取。该行为依赖系统真实、及时地报告挂载卷，仍需真机确认。
- **实现位置**：`UsbReadGrouping.ets` 提供纯分组/门控逻辑；`UsbReadScope.ets` 调用两个卷 API 与 USB API；`ReadScopeDialog.ets` 展示分组、勾选和挂载状态；`Index` 先在范围框中选择，再走原有两次门控和读取确认；`UsbDiskProbe.preparePermissions(groupKeys)` 与 `scan(settings, groupKeys)` 只处理所选型号组；`UsbScanWorker` 请求携带 `groupKeys`。
- **测试**：`tests/read-groups/run.mjs` 覆盖同型号两盘合组、不同型号分组、选中组内任一卷挂载即拒绝、未选组保持挂载、选中组消失仍可按 key 处理、全盘弹出后 USB-only 分组、仍有挂载卷时不生成 USB-only 分组、无卷盘以及无法归类的已挂载卷 fail-closed；`tests/nvme-protocol/scan.test.ts` 覆盖按选定型号组扫描时不会 open/claim 另一台设备。五组测试全部通过。
- **尚需手机/多盘真机验证**：同型号 U 盘与硬盘盒同时接入时 USB VID/PID 是否能正确分组；系统安全弹出后 `getExternalDiskInfos()` 是否保留该组、卷是否变为 `state === 0` 或完全消失；按保存 key 过滤后是否仍能枚举并接管已弹出但在 USB 服务中的设备；手机 USB Hub 下多盘、供电与 OTG 表现。以上未在本环境验证。

## 17. 手机端无线调试准备（当前）

- **工程声明**：`entry/src/main/module.json5` 的 `deviceTypes` 包含 `phone`；`compatibleSdkVersion/targetSdkVersion` 为 `26.0.0`，手机端需具备相应 API 级别。
- **UI 状态**：已有 `Breakpoint.Sm`（<600vp）路径、手机底部页签、标题栏读取/测速入口以及窄屏测速布局；`ReadScopeDialog` 使用可滚动列表和 92% 最大宽度，能初步适配手机。README 仍注明手机布局要在接入真机后单独调优，因此目前属于“可开始首轮真机验收”，不是 UI 已完成。
- **真机与工具**：当前工程电脑运行 HarmonyOS 7，满足鸿蒙电脑版 DevEco Studio 的运行要求；官方该版本支持通过 USB 或无线连接本地真机。开发环境的 hdc 只暴露本机 `127.0.0.1`，因此通过主机终端连接的手机（地址已隐去）不能从该环境直接访问；自动签名与安装仍应在鸿蒙电脑版 DevEco Studio 中完成。
- **无线调试建议**：手机与电脑同一 WLAN；手机“设置 → 系统 → 开发者选项 → 无线调试”显示 IP:端口；DevEco Studio 连接该目标或主机终端执行 `hdc tconn IP:端口`；首次连接需要在手机上确认调试授权。USB-C 口留给带供电的 OTG Hub 与外接盘，Wi-Fi 仅用于 hdc。2.5 英寸机械盘可能超出手机 OTG 供电能力，优先用 U 盘或带供电 Hub。

## 18. 手机首轮反馈与随后回退的尝试（历史）

- **设备信息**：用户手机（型号已隐去）运行 HarmonyOS，报告 API 主版本 `26`；已通过主机终端的 `hdc tconn` 建立无线连接。开发环境的 hdc 包装器仅暴露本机，故以下真机问题由用户截图反馈，尚未由该环境直接操作手机验证。
- **反馈一：读取范围为空**：点击“读取硬盘”只出现“未发现可选的 USB 外接磁盘组”的提示。已确认这一提示对应 `listGroups().checked === true` 且 `groups.length === 0`，说明 API 没有抛错，而是没有可归属的型号组。可能的来源是盘已提前安全弹出、系统不再返回其盘/卷记录，或 USB 与物理盘的厂商/产品 ID 没有按预期对应；不能仅凭截图判断其中哪一种。
- **反馈二：外接测速无法创建临时文件**：报错 `No such file or directory. Open failed, path is: file://docs/storage/External/.../VeloDiskBench-*.tmp`。当前自动外接目标此前直接使用了构造的 `file://docs/storage/External/<uuid>`，没有用户授权的目录权限，也没有把 `volume.path` 的真实路径作为首批候选；这可以解释手机与 PC 的差异。
- **修复措施**：
  - **已在第 19 节回退**：外接目标 URI 改为优先由 `fileUri.FileUri(volume.path).toString()` 获得，并在启动时把真实 `volume.path` 加入候选路径；
  - **已在第 19 节回退**：手机/平板的外接测速在开始前显式调用 `authorizeFolder()`，通过系统文件夹选择器授权可写目录；授权结果持久化，取消授权则不启动；测速页提供“更换文件夹”按钮；
  - **已在第 19 节回退**：保存已授权目录与所属目标 ID，重新进入测速页时优先恢复，权限失效时重新提示；
  - 所有盘均已未挂载时允许 USB-only 分组回退，且 USB VID/PID 按 16 位归一化；
  - “诊断”页新增 USB/外接存储原始枚举与分组结果，方便下一次反馈时直接核对卷 state、物理盘 VID/PID、USB 设备与分组数量。
- **尚未验证**：手机上的系统文件夹选择器能否选择外接卷根目录；授予后是否可直接写入；修复后的读取范围框在盘仍挂载/已弹出两种状态下分别显示哪些组；手机 `usbManager` 是否枚举到该 USB 设备。需要重新签名安装后再次反馈，必要时发送“诊断”页内容。

## 19. PC 外接测速回归与回退（当前）

- **用户反馈**：安装最近一轮手机端修复后，PC 端外接测速在准备阶段报 `No such file or directory`，路径形式变成 `file://co.../mnt/data/external/.../VeloDiskBench-*.tmp`，此前 PC 可以正常创建临时文件。
- **原因**：上一轮为解决手机目录授权问题，把自动外接目标的 `target.uri` 从稳定的 `file://docs/storage/External/<uuid>` 改成了 `FileUri(volume.path).toString()`，并加入了保存/恢复选择器目录与手机预授权流程。PC 原有候选路径逻辑只对 `file://docs/storage/External/` 及 `FileUri` 转换后的路径生效，新 URI 形式使 PC 走了错误的原始 URI 并创建失败；该轮手机修复也没有解决手机识别问题。
- **已回退**：恢复 `target.uri = file://docs/storage/External/<uuid>`；移除 `volumeRootUri()`；移除 `folderUriTargetId` 保存与恢复；移除启动前 `authorizeFolder()` 和手机“更换文件夹”按钮；移除基于 `target.path` 的额外候选；恢复原 `benchmark_device_hint` 文案。重新回到既有的“设备下拉栏 + 自动目录 + 候选路径”PC 流程。
- **保留不回退**：USB 型号组选择框、按型号组权限/扫描过滤、测速清理阶段与文件句柄保护、USB-only 分组回退、诊断页。它们不参与本次 PC 外接目录 URI 的选择。
- **验证状态**：`assembleHap` 的 ArkTS、arm64 原生和 PackageHap 通过（仅 SignHap 受本环境签名材料限制）；五组离线测试继续通过。由于当前环境不能签名并运行 PC 应用，本次回退的 PC 外接文件创建仍需用户在 DevEco 签名安装后复测。版本保持 `0.9.0 / 1006002`。

## 20. 测速页点击侧栏“硬盘”无响应（已修复）

- **现象**：PC 侧边栏进入“性能测试”后，再点击第二个“硬盘”入口没有反应；在概览页点击“硬盘”则能正常进入硬盘页。
- **根因**：`Desktop Navigation` 的路由栈在测速页时是 `[main, benchmark]`。`openHome()` 会 `popToIndex(0)`，但 `openDisks()` 只把 `showHome` 设为 `false`、`benchmarkActive` 设为 `false`，没有从路由栈移除测速页；因此背景的硬盘页状态已切换，但顶层测速 `NavDestination` 仍显示。
- **修复**：`Index.openDisks()` 在侧栏布局且路由栈深度大于 1 时执行 `this.desktopStack.popToIndex(0)`。这样从测速页、设置、诊断、关于等二级路由点击“硬盘”时都会回到主路由并显示硬盘页；若测速正在运行、启动/停止中或清理中，仍由 `blockIfBenchmarkBusy()` 拦截并提示，这是有意保留的互斥。
- **验证**：ArkTS、arm64 原生、PackageHap 通过（仅签名受限），五组离线测试通过。PC 上从测速页返回硬盘页的真机点击仍需用户安装签名版本确认。

## 21. 概览三张功能卡内容居中（已修改待验证）

- **用户反馈**：主页三张功能卡的内容（图标、标题、说明）未居中。
- **修复**：`Index.homeFeatureCard()` 的标题与说明设置 `TextAlign.Center`，卡片 Column 使用 `alignItems(HorizontalAlign.Center)` 与 `justifyContent(FlexAlign.Center)`，在保持 176vp 固定高度、36vp 图标、标题 15fp、说明 12fp 最多三行的同时，让整组内容在卡片内水平、垂直居中。
- **验证**：ArkTS、arm64 原生、PackageHap 通过（仅 SignHap 受本环境签名材料限制），五组离线测试通过。功能卡的实际显示外观仍需用户签名安装确认。

## 22. 开源发布与软件内仓库登记（当前）

- **GitHub CLI**：环境中已有 `gh 2.72.0`，位于 `/data/storage/el2/base/haps/entry/files/bin/gh`；通过设备码流程登录为 GitHub 账号 `WangSonglin992`（https）。
- **公开仓库**：已创建 `https://github.com/WangSonglin992/VeloDisk`，公开（public），默认分支为 `main`。源代码、离线测试、应用图标构建素材、许可与开发文档纳入首次提交；构建产物、签名材料、本地环境、日志和测试自动生成的 TypeScript 不纳入版本库。
- **公开前处理**：`.gitignore` 加入 `/log` 和全部测试生成文件；`VERIFICATION-dev.md`、`PHONE-TEST.md`、`DATA-SAFETY-INCIDENT.md` 中的手机内网地址、手机型号/系统小版本、电脑型号和故障卷标已移除或替换为环境描述；`CONTRIBUTING.md`、`SECURITY.md` 与 `.github/workflows/tests.yml` 已加入，后者在 Node.js 24 上运行五组离线测试。
- **软件内登记**：`AboutPage.ets` 的 `APP_REPO_URL` 设置为公开仓库地址。关于页“开源与致谢 → 本应用 · 开源仓库”显示 `VeloDisk` 版权与仓库链接；点击链接通过 `ohos.want.action.viewData` 交给系统浏览器，若设备没有可用浏览器则回退为复制链接并提示。上游 DiskInfo、CrystalDiskInfo、CrystalDiskMark 的链接也统一改为浏览器打开。
- **验证**：GitHub 推送与 Actions 结果见仓库页面；软件内新链接和功能卡居中仍需用户安装最终签名构建确认。应用版本保持 `0.9.0 / 1006002`。

## 23. 设备支持范围收敛为仅 2in1（当前）

- **用户要求**：不要继续声明手机、平板等未通过验收的设备形态，把功能范围收敛到实际支持的设备。
- **Manifest**：`entry/src/main/module.json5` 的 `deviceTypes` 从 `["2in1", "tablet", "phone"]` 改为 `["2in1"]`；`entry/src/ohosTest/module.json5` 原本就是仅 `2in1`。`compatibleSdkVersion` / `targetSdkVersion` 仍为 `26.0.0`，包名和版本号不变。
- **文档**：README 的设备支持范围改为“仅 2in1/PC，手机和平板不在支持范围”；`PHONE-TEST.md` 改名为历史试验记录并明确不代表当前功能；`CONTRIBUTING.md` 同步说明发行目标。现有移动端响应式代码仅作为历史实现保留，不再通过 manifest 分发或宣称支持。
- **打包验证**：ArkTS、arm64 原生与 PackageHap 通过（仅 SignHap 受本环境签名材料限制）；五组离线测试通过。最终 HAP 的 `pack.info` 中模块与 package 的 `deviceType` 均为 `["2in1"]`，版本仍为 `0.9.0 / 1006002`。
- **上架**：应用市场配置时应选择 2in1/PC 设备形态；该 HAP 不能在手机或平板安装，签名后仍建议在 2in1 真机确认功能卡居中、仓库链接与扩展分辨率布局。

## 24. AppGallery 应用图标透明角修复（当前）

- **问题**：`icon-build/store_icon_1024.png`、`store_icon_216.png` 和 `store/icon/appgallery_icon_400.png` 都带透明圆角（RGBA，四角透明）。AGC 对 HarmonyOS 2in1 要求图标为正方形 216×216 或 1024×1024 PNG，上架检测 FAQ 还明确禁止透明像素和自行裁剪的圆角；当前素材直接上传会被拒收。
- **修复**：新增 `tools/make_store_icon.py`，从当前的 1024×1024 不透明背景层与前景层做 alpha 合成后转换为 RGB，生成 `icon-build/store_icon_1024.png`、`icon-build/store_icon_216.png`、`store/icon/appgallery_icon_1024.png`、`store/icon/appgallery_icon_216.png`。同时修复 `tools/make_icon.py` 中保存带透明角 composite 的旧逻辑。
- **验证**：新图标为 1024×1024 与 216×216 RGB PNG，无 alpha 通道，四角不透明，文件小于 3 MB；应用包中的分层图标不需要重新构建。AGC 提交时优先上传 `store/icon/appgallery_icon_1024.png`。旧的 400×400 透明圆角上传图已删除，避免误选。

## 25. AppGallery 上架检测两项失败修复（当前）

- **失败一（调试信息）**：上传的 `.app` 内 `entry-default.hap/module.json` 的 `app` 节点包含 `"buildMode":"debug"` 和 `"debug":true`。原因是签名使用 Release 配置，但本地 `build-profile.json5` 产品的 `buildOption.debuggable` 为 `true`，并且 DevEco 之前按 Debug 模式编译。已将该本地产品配置改为 `"debuggable": false`，并以 Release 模式重新构建。新包内为 `buildMode: release`、`debug: false`，不再包含 `"debug":true`。
- **失败二（ACL 声明不一致）**：AGC 检测到包内声明 `ohos.permission.FILE_ACCESS_PERSIST`，但发布 Profile 的 `allowed-acls` 为空。当前界面没有可使用该持久化文件夹授权功能的入口，因此从 `entry/src/main/module.json5` 移除了这个未使用权限；发布 Profile 无需申请或添加 ACL。
- **新包验证**：
  - 权限只剩 `ohos.permission.GET_STORAGE_VOLUME_INFO`，`allowed-acls: []` 与 Profile 一致；
  - Profile 类型 `release`、分发类型 `app_gallery`、包名 `com.damncabbage.velodisk`；
  - `hap-sign-tool verify-app` 对 `.app` 校验成功，摘要与签名链通过；
  - 版本仍为 `0.9.0 / 1006002`，设备类型仅 `2in1`；
  - 重建产物为 `build/outputs/default/DiskInfo-NVMe-default-signed.app`（约 2.49 MB）。
- **第三项“鸿蒙生态规则检测”告警**：截图只显示告警汇总，未包含“详情”报告，无法从工程侧判断具体规则；它不同于前两项的“不通过”，需要用户在 AGC 点击“详情”提供报告后处理。

## 26. USB-NVMe 硬盘盒读取失败排查（当前）

- **用户现象**：HarmonyOS 2in1 连接产品名为 `NVME USB3.2` 的外接 SSD。诊断页显示 `usb=5421:1411`，换算为十六进制是 `0x152D:0x0583`（JMicron JMS583 Gen2）；`NVMe Identify Controller` 在数据阶段失败，返回 `CSW 1, sense 0x4/0x44/0x83`，随后 ATA 回退也不被该 NVMe 桥接器接受。卷能挂载，容量约 1 TB。
- **协议核对**：对照 smartmontools 的 `sntjmicron` 实现，命令负载布局和 CDB 字段一致，但原实现只做了 NVM 命令和 data-in 两段，缺少第三步 `proto_response (0xF)` 的 512 字节响应读取与 NVMe 完成状态校验；在失败时也没有读取这一响应。
- **已补强**：
  - JMS583 完整三阶段：NVM command → data/no-data → response，校验 `NVME` 签名并读取 word 5 的 NVMe completion status；
  - 数据阶段失败时仍尝试读取一次响应用于清理桥接状态，再进入原有瞬时错误重试；
  - 对 4 KiB Identify Controller 数据阶段返回的特定硬件错误（sense key 0x04 或 ASC 0x44），额外尝试一次 512 字节只读 Identify；所需序列号、型号、固件、总容量字段均在前 512 字节内，随后补齐为 4096 字节交给 native 解析；
  - 诊断页增加 USB 序列/固件版本（`bcdDevice`）、厂商名和接口 class/subclass/protocol；错误提示对硬件错误建议重新插拔后重试。
- **边界与验证**：离线 NVMe 测试覆盖三阶段响应、瞬时失败重试和 4096→512 回退；真机尚未复测。部分 JMS583 固件/SSD 组合本身会对 Identify Controller 返回硬件错误（上游也有重新插拔后恢复的报告），若新包仍失败，需要重新插拔硬盘盒并对照 CrystalDiskInfo 验证是否为桥接器/磁盘兼容性问题。
- **构建标识**：SMART engine 从 `9.9.4-harmony.37` 提升到 `9.9.4-harmony.38`，可在“诊断”页确认运行的是包含本次协议改动的新包。

## 27. 序列号半隐藏与导出时选择（当前）

- **界面行为**：序列号默认显示前半部分，后半部分以 `•` 覆盖；同长度奇数时至少隐藏一半。点击设备信息行旁的眼睛按钮切换完整显示，再点一次恢复半隐藏；切换磁盘时恢复默认半隐藏。
- **导出行为**：移除设置页原来的全局“隐藏序列号”开关，改为导出面板中的“隐藏部分序列号”开关，默认开启，同时对 TXT 和 PNG 健康报告生效；Benchmark 报告不含序列号，因此不显示该选项。
- **实现位置**：新增纯函数 `SerialPrivacy.maskSerialHalf()`；`InfoEntry` 增加 `revealable`；`DeviceInfoGrid` 增加眼睛按钮及无障碍文本；`ExportSheet.onExport(format, maskSerial)` 把本次选择传给健康报告；`buildHealthReport(maskSerial)` 使用全量机器信息并按选择遮蔽；旧 Settings/Preferences 的 `hideSerial` 字段与界面移除。
- **测试**：`tests/report` 增加偶数、奇数、单字符和空序列号断言。版本保持 `0.9.0 / 1006002`。ArkTS、native、PackageHap、SignHap、PackageApp 与 SignApp 全部通过；五组离线测试通过。序列号眼睛按钮、导出面板开关和 JMS583 真机读取仍需要安装新调试包后在设备上确认。

## 28. AGC 开发者名称一致性修复（当前）

- **审核反馈**：AGC 提示“应用内关于模块展示的公司名称与在 HarmonyOS 开发者中心提交的开发者信息不一致”。开发者中心登记为个人开发者 **王松林**，签名证书主体也是该姓名；应用关于页此前显示别名 `damncabbage`，与审核名称不一致。
- **修复范围**：关于页“开发者”在全部六个 locale 资源中改为 `王松林`；关于页版权署名、根目录与 rawfile 内的 VeloDisk LICENSE / THIRD_PARTY_NOTICES、仓库 LICENSE、README 中的 VeloDisk 修改部分署名统一为 `王松林`；`AppScope/app.json5` 的 `vendor` 改为 `王松林`。邮箱 `damncabbage@163.com`、品牌 `VeloDisk`、包名 `com.damncabbage.velodisk`、版本 `0.9.0 / 1006002` 保持不变。
- **构建验证**：以 `release` 签名构建 `.app`，`CompileArkTS`、`PackageHap`、`SignHap`、`PackageApp`、`SignApp` 全部通过；新包 `vendor` 为 `王松林`，`buildMode` 为 `release`、`debug` 为 `false`，权限仍只有 `ohos.permission.GET_STORAGE_VOLUME_INFO`。`resources.index` 含 UTF-8 编码的 `王松林`，不再含用作展示名的 `damncabbage`；包名、邮箱与仓库地址中的 `damncabbage` 不属于展示名。
- **签名与测试**：`hap-sign-tool verify-app` 成功，Profile 为 `release` / `app_gallery`、bundle 为 `com.damncabbage.velodisk`；`tests/report` 与 `tests/read-groups` 通过。应用逻辑代码未改动，本轮上架需上传重新构建的 APP，并在 AGC 重新运行生态检测。
- **交付**：`dist/VeloDisk-0.9.0-release-signed.app`，SHA-256 `d9cdbd27c8c95abad734fde2a76b4b6b4267ee3f32d66edc008da4ccd7cfab46`。本机 `build-profile.json5` 已恢复为 `default` 调试签名，方便继续在 DevEco 运行。
