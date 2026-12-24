# 🎅 圣诞帽 for macOS

给桌面图标、程序坞和菜单栏图标戴上圣诞帽。移植自别小枝的 Windows 项目
[santa-hat-instrumentality-project](https://github.com/biexiaozhi/santa-hat-instrumentality-project)。

## 下载安装

从 [Releases](https://github.com/m2zy1/ChristmasHat/releases/latest) 下载 zip，解压后把“ChristmasHat”拖进“应用程序”文件夹。
需要 macOS 14 或更高版本，支持 Apple 芯片和 Intel。

## 构建与运行

需要 macOS 14 或更高版本，以及 Xcode 或命令行工具。

```bash
git clone https://github.com/m2zy1/ChristmasHat.git && cd ChristmasHat
```

```bash
./build.sh
```

```bash
open build/ChristmasHat.app
```

首次点击“启动”时，macOS 会请求“辅助功能”权限，用来读取图标位置。授权后会自动开始。
帽子画在透明且不响应鼠标的窗口上，不会修改任何图标。

`build.sh` 优先使用钥匙串里的 Apple Development 证书签名，这样重新构建后不用再次授权。
没有证书时使用临时签名，每次构建后都要重新授权。也可以用 `SIGN_ID` 指定证书。

## 相对原项目的改动

- 用 Swift、AppKit 和 Core Animation 重写，动画参数和 SVG 素材沿用原项目。
- 任务栏对应程序坞，右侧托盘对应菜单栏图标。积雪会贴合程序坞的圆角。
- 程序坞比任务栏短，所以企鹅单程至少滑 5 秒，留出做动作的时间。
- 帽子款式跟随图标，图标移动后款式不变。
- 面板选项会保存。飘雪不再依赖“桌面图标”选项。
- 全屏应用中只保留飘雪。
- 没有移植自动更新，原项目的更新包只适用于 Windows。

## 已知限制

- 程序坞在屏幕左右两侧时，只有帽子，没有积雪和企鹅。
- 多显示器时，只给当前活动菜单栏上的图标戴帽。

## 致谢

感谢[别小枝](https://space.bilibili.com/56322976)创作并开源了
[santa-hat-instrumentality-project](https://github.com/biexiaozhi/santa-hat-instrumentality-project)。
本项目的创意、帽子等全部 SVG 素材、动画设计和参数都来自原项目。喜欢的话，请给原项目点个 Star。

移植版的问题请在[本仓库](https://github.com/m2zy1/ChristmasHat/issues)反馈，不要打扰原作者。

## 许可

原项目版权归别小枝所有，按[非商业使用许可协议](./LICENSE)授权，本移植版同样适用，禁止商用。
