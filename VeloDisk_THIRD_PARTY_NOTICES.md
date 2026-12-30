# VeloDisk 第三方组件与致谢

VeloDisk 是一个独立的 HarmonyOS 项目。特别感谢李晨（Li Chen）以及华为应用市场上已上架的 **DiskInfo** 应用（`com.52wfun.diskinfo`）和同名开源项目：它们为 VeloDisk 提供了基础、协议实现参考和工作起点。也感谢 hiyohiyo 与 CrystalDiskInfo / CrystalDiskMark 社区。VeloDisk 与这些项目没有从属或官方背书关系。

本应用在上游 DiskInfo 的基础上增加了 USB-NVMe 桥接传输、本地/外接存储性能测试、TXT/PNG 报告、Superdesign 三风格界面、VeloDisk 品牌与图标、设备下拉栏等修改。上游 CrystalDiskInfo 与测速方法参考的 CrystalDiskMark 的许可全文（MIT）随应用一并分发；本文件列出第三方组件、内嵌资源和新增代码，不改变上游许可条款。

## 一、CrystalDiskInfo 派生组件

- ATA / NVMe SMART 属性解析（`entry/src/main/cpp/core/cdi_interpret.*`、`cdi_types.h`）— MIT — Copyright (c) 2008-2023 hiyohiyo
- SMART 属性名称数据（`entry/src/main/resources/rawfile/smart/*.json`，取自 CrystalDiskInfo 语言文件）— MIT — Copyright (c) 2008-2023 hiyohiyo

## 二、CrystalDiskMark 测速参考

CrystalDiskMark 的测试项目（SEQ / RND 块大小、队列深度与线程数）、5 秒单次测量、5 秒测试间隔、预热后取正式测试最好成绩的聚合方式，以及界面中的配置名称，均参考 CrystalDiskMark（MIT，Copyright (c) 2007-2026 hiyohiyo）及其公开源码与文档。

VeloDisk 的原生测速引擎（`entry/src/main/cpp/benchmark.*`）和 ArkTS 测速界面（`BenchmarkService`、`BenchmarkPage`）独立实现，未直接复制 CrystalDiskMark 的源代码，也不包含其 Windows 可执行文件或 DiskSpd 二进制。由于运行平台、I/O 提交方式、文件系统与 USB 桥接链路不同，本应用的测速结果不应与 Windows 版 CrystalDiskMark 的数值直接等同。

## 三、上游 DiskInfo 与 VeloDisk 新增

- ArkTS 界面、设置与本地化（`entry/src/main/ets`）— MIT — Copyright (c) 2026 李晨
- USB 大容量存储传输：BOT / SCSI / ATA 透传（`entry/src/main/ets/service/UsbAtaTransport.ets`）— MIT — Copyright (c) 2026 李晨
- SMART 结果序列化（`entry/src/main/cpp/core/cdi_json.*`）— MIT — Copyright (c) 2026 李晨
- N-API 封装与构建脚本（`entry/src/main/cpp/napi_init.cpp`、`CMakeLists.txt`）— MIT — Copyright (c) 2026 李晨
- USB-NVMe 桥接传输、NVMe 探测接入与 N-API `interpretNvme`（`UsbNvmeTransport.ets`、`UsbDiskProbe.ets`、`UsbAtaTransport.ets`、`napi_init.cpp`）— MIT — Copyright (c) 2026 VeloDisk contributors
- NVMe SMART 解析中的通电时间标记修正（`cdi_interpret.cpp`）— MIT — Copyright (c) 2026 VeloDisk contributors
- 离线协议测试（`tests/nvme-protocol/`）— MIT — Copyright (c) 2026 VeloDisk contributors
- CrystalDiskMark 风格测速引擎、测速服务与测速页面（`entry/src/main/cpp/benchmark.*`、`entry/src/main/ets/service/BenchmarkService.ets`、`entry/src/main/ets/pages/BenchmarkPage.ets`）— MIT — Copyright (c) 2026 VeloDisk contributors
- VeloDisk 品牌、界面设计、三风格系统、报告导出、设备下拉栏与品牌图标 — Copyright (c) 2026 damncabbage

USB-NVMe 桥接命令格式在实现时参考了 CrystalDiskInfo 的 `AtaSmart.cpp`（MIT，Copyright (c) 2008-2023 hiyohiyo）以及 smartmontools 的 `scsinvme.cpp`（GPL-2.0-or-later，Copyright (C) 2020-25 Christian Franke、2018 Harry Mallon）的协议行为；本应用未包含 smartmontools 源代码。VeloDisk 的 ArkTS 传输实现按协议重新编写。

## 四、品牌与素材

- VeloDisk 应用图标为项目原创设计：深靛蓝底、圆形速度仪表与白色 V 字标记；不再使用上游 DiskInfo 的图标。
- 界面中的系统图标来自 HarmonyOS 系统符号；字体使用系统默认 HarmonyOS Sans。
- `store/icon/appgallery_icon_400.png` 为 VeloDisk 自己的应用商店图标。

## 五、许可全文

CrystalDiskInfo 组件、CrystalDiskMark 测速参考、上游 DiskInfo 与 VeloDisk 新增代码均采用 MIT 许可。上游及测速参考的许可全文见应用内「MIT License」和许可查看器；本项目许可全文见应用内「VeloDisk License」及仓库根目录的 `LICENSE`。smartmontools 仅作协议行为参考，未随本应用分发其代码。

## 六、特别致谢

- **DiskInfo（华为应用市场已上架应用）** — 李晨（Li Chen），`com.52wfun.diskinfo`；感谢该应用与开源项目为硬盘健康检测、USB 桥接和本项目的起点所做的工作。
- CrystalDiskInfo / CrystalDiskMark — hiyohiyo 与所有贡献者。
- 所有提交问题、测试设备、翻译和开源工具的作者与贡献者。
