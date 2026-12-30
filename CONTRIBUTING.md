# 参与 VeloDisk 开发

感谢你关注 VeloDisk。项目基于 MIT 许可开源，提交贡献即表示你同意以相同许可发布你的修改。

## 开发环境

- HarmonyOS 应用开发工具与 API 26 SDK；
- Node.js 24（仅运行离线测试）；
- 本项目使用 ArkTS 与 C++ 编写，应用包名为 `com.damncabbage.velodisk`；当前发行目标仅支持 HarmonyOS `2in1`，手机与平板不在支持范围。

构建前请在项目根目录创建本地 `build-profile.json5`，可参考 `build-profile.json5.sample` 填写自己的签名材料。**不要提交** `build-profile.json5`、`local.properties`、`signing/`、`.dev/` 或任何证书、密钥、Token、设备日志与个人路径。

示例构建命令（替换为你的 HarmonyOS CLI/DevEco 安装路径）：

```sh
sh .dev/local/build-app.sh --mode module \
  -p product=default -p module=entry@default \
  -p buildMode=debug assembleHap --no-daemon
```

## 离线测试

测试不依赖设备或 HarmonyOS SDK。使用 Node.js 24 在仓库根目录运行：

```sh
for t in nvme-protocol report benchmark-path disk-activity read-groups; do
  node tests/$t/run.mjs || exit 1
done
```

部分测试会从 `entry/src/main/ets` 复制源文件到测试目录；这些自动生成的 `.ts` 文件已在 `.gitignore` 中排除，请只修改真实源文件和对应的 `tests/` 测试。

## 提交建议

1. 从 `main` 创建分支并保持改动聚焦。
2. 对外接磁盘、SMART 透传、强制卸载与写入清理的改动，请同时更新 `tests/` 和 `VERIFICATION-dev.md`。
3. 涉及界面或平台行为的改动，请说明验证设备、系统版本、签名方式和操作步骤。
4. 不要在 Issue、提交或截图中公开序列号、卷标、手机 IP、账号 Token 或其他个人信息。
5. 提交 Pull Request 前确认：
   - 五组离线测试通过；
   - 构建无新增编译错误；
   - `git diff` 中没有签名材料、个人路径和生成的构建产物。

## 安全与数据

VeloDisk 会通过 USB 读取 SMART 数据，并可在用户明确确认后写入测速文件。调试这些路径时请优先使用无重要数据的测试盘，必要时先完整备份。安全问题请按 [SECURITY.md](SECURITY.md) 私下报告，不要直接公开利用细节或真实故障磁盘的数据。
