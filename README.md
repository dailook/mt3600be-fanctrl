# mt3600be-fanctrl

一款适用于 **GL.iNet GL-MT3600BE** 机型的 OpenWrt 固件风扇控制插件。

![mt3600be 风扇控制效果示意图](https://raw.githubusercontent.com/dailook/mt3600be-fanctrl/main/fanctrl.png)

## 简介

本插件为 GL-MT3600BE（百兔路由器）提供图形化的风扇调速管理界面，支持在 LuCI Web UI 中实时查看温度、调节风扇转速策略。

- **UI 源自**：[XIAOZHAOXSXH/gl-fanctrl](https://github.com/XIAOZHAOXSXH/gl-fanctrl)，使用 AI 进行修改以适配标准 OpenWrt，并加入了个人需求与功能扩展。
- **驱动兼容**：同时支持 OpenWrt 闭源厂商驱动和开源主线驱动源码（mt76 系列）。

## 功能特性

- 🌡️ 实时显示 CPU / WiFi 芯片温度/ 网口温度
- 🔄 多种风扇调速模式（自动温控 / 自定义曲线 / 手动固定调速）
- 🎛️ LuCI Web 界面操作，无需命令行
- 📦 标准 OpenWrt package 结构，编译即用
- 🔧 兼容闭源驱动 & 开源主线驱动

---

## 安装与编译指南

### 前提条件

请确保已经搭建好 OpenWrt 源码编译环境，并成功拉取了 OpenWrt 源码。

### 步骤一：拉取插件源码到 package 目录

在你的 OpenWrt 源码根目录下执行：

```bash
cd package
git clone https://github.com/dailook/mt3600be-fanctrl.git luci-app-fanctrl
```

> **注意**：克隆时请把目录名指定为 `luci-app-fanctrl`，以与 Makefile 中定义的包名保持一致。

### 步骤二：在 menuconfig 中选择插件

返回 OpenWrt 源码根目录，进入配置菜单：

```bash
cd ..
make menuconfig
```

在图形界面中依次进入以下路径，用空格键把插件选中为 `<*>`（编译进固件）：

```text
LuCI  --->
    Applications  --->
        <*> luci-app-fanctrl
        <*> luci-app-fanctrl
```

> 选择完成后按 `ESC` 退出，选 **Save** 保存配置，再选 **Exit** 退出 menuconfig。

### 步骤三：编译

可根据需要选择**全量编译固件**或**仅编译插件包**。

#### 方法 A：全量编译完整固件

```bash
# 预下载依赖（推荐首次编译时执行）
make download -j8 V=s

# 开始编译（多线程，出错自动停止）
make -j$(nproc) V=s
```

编译完成后，带该插件的固件镜像生成在 `bin/targets/` 对应的架构目录下。

#### 方法 B：仅单独编译插件（生成 .apk）

不想重编整个固件时，可单独编译该插件包：

```bash
make package/luci-app-fanctrl/compile V=s
```

生成的 `.apk` 位于 `bin/packages/<设备架构>/base/`，可安装到已刷好 OpenWrt 的设备：

```bash
# 1. 把 apk 传到路由器 /tmp
scp luci-app-fanctrl_*.apk root@192.168.1.1:/tmp/

# 2. SSH 登录并安装
opkg install /tmp/luci-app-fanctrl_*.apk

# 3. 重启服务
/etc/init.d/fanctrl restart
```

---

## 使用方法

1. 浏览器打开路由器的 LuCI 管理页面（默认地址通常为 `http://192.168.1.1`）。
2. 在左侧菜单找到 **系统(System) → 风扇控制 (Fan Control)**。
3. 选择调速模式，设置温度阈值与对应的风扇转速百分比。
4. 点击右下角 **保存并应用 (Save & Apply)**，插件立即生效。

## 注意事项

- 本插件专为 GL-MT3600BE 硬件编写，其他机型使用前请确认 PWM 风扇引脚与温度传感器节点路径是否一致。
- 首次使用建议先用较低的固定转速测试，确认风扇运转正常且无异响后，再切换为自动温控模式。
- 如遇 Bug 或有功能建议，欢迎在 GitHub 提交 Issue。

## 致谢

- [XIAOZHAOXSXH/gl-fanctrl](https://github.com/XIAOZHAOXSXH/gl-fanctrl) — UI 原型提供者
