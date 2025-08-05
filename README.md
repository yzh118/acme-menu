# acme-menu
菜单式操作！简单的使用中文申请免费证书。支持HTTP验证、DNS记录验证。
## 正文
一键命令：
Github仓库脚本：
```
wget --no-check-certificate -N -O acme-menu.sh https://raw.githubusercontent.com/yzh118/acme-menu/refs/heads/main/acme-menu.sh && chmod +x acme-menu.sh && bash acme-menu.sh
```
8-8-8-8.top CDN加速下载脚本：
```
wget --no-check-certificate -N -O acme-sp.sh https://8-8-8-8.top/acme-sp.sh && chmod +x acme-sp.sh && bash acme-sp.sh
```
### 使用教程：
1. 安装依赖，菜单中输入“1”自动安装依赖。
2. 安装acme.sh，菜单中输入“2”自动安装。
3. 注册账户，随便输入一个邮箱即可注册。
4. 选择方式安装，可选：
- HTTP文件验证申请
- DNS记录验证申请
5. HTTP验证大致流程：
- 1. 确保80端口开放
- 2. 根据指引操作
6. DNS验证大致流程：
- 1. 首次申请脚本会自动获取需要添加的TXT验证记录信息，将它添加上即可。
- 2. 为确保记录生效，添加记录后最好等待一分钟再回车确认申请（将域名托管至Cloudflare可省去等待步骤）。
7. 部分功能不完善，非必要不建议使用。
## 注意！
2025-08-05 本脚本完整功能已经集成进[VPS Manager](https://github.com/yzh118/VPSManager)中，**VPS Manager**脚本功能更多。
