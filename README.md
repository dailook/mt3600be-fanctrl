# mt3600be-fanctrl

一款适用于 **GL.iNet GL-MT3600BE** 机型的 OpenWrt 固件风扇控制插件。

![mt3600be 风扇控制效果示意图](https://raw.githubusercontent.com/dailook/mt3600be-fanctrl/main/fanctrl.png)

## 简介

本插件为 GL-MT3600BE（百兔路由器）提供图形化的风扇调速管理界面，支持在 LuCI Web UI 中实时查看温度、调节风扇转速策略。

- **UI 源自*https://github.com/XIAOZHAOXSXH/gl-fanctrl*：，使用 AI 进行修改以适配标准 OpenWrt，并加入了个人需求与功能扩展。
- **驱动兼容**：同时支持 OpenWrt 闭源厂商驱动和开源主线驱动源码（mt76 系列）。

## 功能特性

- 🌡️ 实时显示 CPU / WiFi 芯片温度
- 🔄 多种风扇调速模式（自动温控 / 固定转速 / 自定义曲线）
- 🎛️ LuCI Web 界面操作，无需命令行
- 📦 标准 OpenWrt package 结构，编译即用
- 🔧 兼容闭源驱动 & 开源主线驱动

## 安装与编译

### 前提条件

已搭建好 OpenWrt 编译环境（参考 ）。

### 步骤一：拉取插件源码到 package 目录

在你的 OpenWrt 源码根目录下执行：

```bash
cd package
git clone https://github.com/dailook/mt3600be-fanctrl.git luci-app-fanctrl

