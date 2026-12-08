# 原生液态玻璃标签栏（实验功能）

目标：YouTube Music **9.49.2**，iOS **27**。基于 Nakiriw/YTMusicUltimate 的 e5530b1；iOS 26 及以上提供开关，较旧系统继续使用原标签栏。9.49.2 的私有视图结构、实际液态材质及交互尚需真机验证。

## 构建和启用

1. 将本分支文件提交到你的 fork。
2. 在 Actions 运行 **Build native tab bar tweak**，从成功的运行中下载 `.deb` artifact。此工作流只编译插件，不需要 IPA，不发布 Release。
3. 要生成 IPA，继续运行项目原有的 **Build and Release YTMusicUltimate**，选择包含这些修改的分支，提供你自己的 9.49.2 已解密 IPA 下载地址。它会编译并注入同一份源码。
4. 安装后打开 YTMusicUltimate → 标签栏设置 → **原生液态玻璃标签栏**。通过设置页右上角的应用按钮重启，或完全退出后重新打开 App。
5. 关闭此开关后，同样重启 App 恢复。插件总开关也必须开启。

保留原来的隐藏标签、隐藏文字、插件下载页和启动页设置。隐藏文字只隐藏视觉标题，VoiceOver 仍有标签名称。迷你播放器沿用原来的样式。上游“启动到下载页”目前使用的 `BHdownloadsVC` 与插件创建的 `FEytmu_downloads` 标识不同，本次未修改这项既有行为，需另行验证。

## 原理与范围

真正的 UIKit `UITabBar` 嵌入 `YTPivotBarView`，读取最终 renderer 的标签顺序和原按钮的图标、标题、选中状态。点击时校验原按钮当前的 pivotIdentifier，再向原按钮发送一个已注册的事件。不会自行构造 YouTube 路由，也不会修改播放逻辑。

原始子视图保留；仅在标签映射、选择状态、原生材质和空间检查全部通过后隐藏它们。标签栏严格限制在原来的占位内，不向上覆盖迷你播放器。占位不足时保留原导航，日志会说明原高度及系统需要的高度。这意味着某些布局下会主动退回原标签栏。

启动时仅在开关开启时尝试把内存中的 `UIDesignRequiresCompatibility` 设为 `NO`，不改磁盘上的签名包，不伪造宿主 Mach-O 的 SDK 版本。这是进程范围的 UIKit 兼容设置，可能同时影响其他系统控件。新版本 dylib 本身不能保证旧 SDK 的宿主采用新外观；如果无法确认系统玻璃材质，保留原导航，不用模糊背景冒充原生标签栏。

设计参考：[EeveeSpotify 的 GlassTabBar.x.swift](https://github.com/SideloadLabs/EeveeSpotifyReincarnated/blob/bab99bfe3dc08a216da74eca3966f079d115b546/Sources/EeveeSpotify/LiquidGlass/GlassTabBar.x.swift)。本实现使用 Objective-C/Logos，未引入 Spotify 的私有类或实验参数。

## 检查日志

控制台筛选 `[YTMU NativeTabBar]`：

- `Native Liquid Glass tab bar active`：适配器通过检查并显示。
- `waiting for complete renderer/button mapping`：9.49.2 视图尚未准备好，或私有结构与现有头文件不同。
- `selected tab not yet known`：未读到可信的选中状态，继续使用原栏。
- `native glass material unavailable`：系统未创建可识别的原生材质，检查宿主 SDK/兼容模式。
- `slot ... native bar needs ...`：原占位不足，继续使用原栏。

启动准备最多重试 40 次，每次间隔 0.25 秒；布局变化和回到前台仍会重新同步，不使用永久轮询。

## 真机验收清单

- 冷启动立即出现可点击的导航；前后台切换后标题、图标和液态选中态正常。
- 逐一切换每个标签、重复点击当前标签，确认页面与选中态一致且只触发一次导航。
- 分别隐藏首页、Samples、探索、媒体库、下载页；更换启动页后重启，确认顺序和路由正确。
- 打开插件下载页，确认仍是原来的下载页面；隐藏文字后，VoiceOver 仍读出标签名称。
- 启动/停止播放、展开/收起播放器、显示键盘、旋转设备、改变文字大小，确认迷你播放器和最后一行内容不被遮挡。
- 开关 OLED 主题、浅色/深色模式，确认玻璃后没有原标签栏的实色背景。
- 关闭功能或插件总开关并重启，确认恢复原来的导航、可访问性和点击。
- 若回退，请记录日志、系统版本、9.49.2 截图及设备型号。静态编译和离线测试不能代替上述验收。

## 离线测试

```sh
cc -std=c11 -Wall -Wextra -Werror Tests/test_native_tab_bar_policy.c -o /tmp/native-tabbar-policy
/tmp/native-tabbar-policy
```

测试运行实际使用的 C 策略函数，覆盖无效/不足的布局空间、标签数量以及缺失、冲突和变化的选择状态；不模拟 UIKit 渲染。

macOS 上可运行 `bash Tests/run-native-tabbar-tests.sh`。它创建并删除自己的临时模拟器，使用真实 UIKit 控件测试适配器的数据映射、单次事件转发、过期路由、重复标签、恢复状态及材质几何检查。应用的私有数据边界由测试夹具替代，不能证明 9.49.2 的真实私有接口兼容。Windows 上只能交叉编译这个测试，不能运行它。
