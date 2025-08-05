#!/bin/bash

# ACME 证书申请脚本 (acme-sp.sh)
# 支持 Let's Encrypt 和其他 ACME 服务器
# 支持 HTTP-01 和 DNS-01 验证方式

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 默认配置
ACME_DIR="/root/.acme.sh"
CERT_DIR="/etc/ssl/certs"
KEY_DIR="/etc/ssl/private"
WEB_ROOT="/var/www/html"
ACME_SERVER="https://acme-v02.api.letsencrypt.org/directory"

# 检查是否为root用户
check_root() {
    if [ "$(id -u)" != "0" ]; then
        echo -e "${RED}错误：必须以root用户运行此脚本${NC}"
        exit 1
    fi
}

# 检测系统类型
detect_system() {
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS=$ID
    elif [ -f /etc/centos-release ]; then
        OS="centos"
    else
        OS="unknown"
    fi
    echo -e "${BLUE}检测到系统: $OS${NC}"
}

# 安装依赖
install_dependencies() {
    echo -e "${BLUE}正在安装依赖...${NC}"
    
    case $OS in
        "ubuntu"|"debian")
            apt-get update
            apt-get install -y curl socat openssl
            ;;
        "centos"|"rhel"|"fedora")
            yum install -y curl socat openssl
            ;;
        *)
            echo -e "${RED}不支持的操作系统${NC}"
            exit 1
            ;;
    esac
    
    echo -e "${GREEN}依赖安装完成${NC}"
}

# 安装 acme.sh
install_acme() {
    if [ -f "$ACME_DIR/acme.sh" ]; then
        echo -e "${YELLOW}acme.sh 已安装，是否重新安装？${NC}"
        read -p "重新安装将清除现有配置 (y/N): " reinstall
        if [ "$reinstall" != "y" ] && [ "$reinstall" != "Y" ]; then
            return 0
        fi
        # 删除现有安装
        rm -rf "$ACME_DIR"
    fi
    
    echo -e "${BLUE}正在安装 acme.sh...${NC}"
    
    # 创建目录
    mkdir -p "$ACME_DIR"
    cd "$ACME_DIR"
    
    # 提示用户输入邮箱
    read -p "请输入邮箱地址 (用于证书通知): " email
    if [ -z "$email" ]; then
        echo -e "${RED}邮箱地址不能为空${NC}"
        return 1
    fi
    
    # 下载 acme.sh
    curl https://get.acme.sh | sh -s email="$email"
    
    # 重新加载环境变量
    source ~/.bashrc
    
    # 设置默认CA
    "$ACME_DIR/acme.sh" --set-default-ca --server letsencrypt
    
    echo -e "${GREEN}acme.sh 安装完成${NC}"
}

# 注册ACME账户
register_account() {
    echo -e "${BLUE}注册ACME账户${NC}"
    read -p "请输入邮箱地址: " email
    
    if [ -z "$email" ]; then
        echo -e "${RED}邮箱地址不能为空${NC}"
        return 1
    fi
    
    # 检查是否已有账户配置
    if [ -f "$ACME_DIR/account.conf" ]; then
        echo -e "${YELLOW}检测到现有账户配置，是否更新邮箱？${NC}"
        read -p "更新邮箱将重新注册账户 (y/N): " update_email
        if [ "$update_email" = "y" ] || [ "$update_email" = "Y" ]; then
            # 备份并删除现有配置
            mv "$ACME_DIR/account.conf" "$ACME_DIR/account.conf.bak"
            echo -e "${BLUE}已备份现有配置${NC}"
        fi
    fi
    
    # 注册新账户
    "$ACME_DIR/acme.sh" --register-account -m "$email" --server "$ACME_SERVER"
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}账户注册成功${NC}"
    else
        echo -e "${RED}账户注册失败${NC}"
        echo -e "${YELLOW}建议：选择选项11清理配置后重新安装${NC}"
        return 1
    fi
}

# 验证域名格式
validate_domain() {
    local domain=$1
    
    # 检查是否为通配符域名
    if [[ "$domain" =~ ^\*\. ]]; then
        # 通配符域名格式正确
        return 0
    elif [[ "$domain" =~ ^\*[^.]+ ]]; then
        # 错误的通配符格式（缺少点号）
        echo -e "${RED}错误：通配符域名格式不正确${NC}"
        echo -e "${YELLOW}正确格式：*.example.com${NC}"
        echo -e "${YELLOW}错误格式：*example.com${NC}"
        return 1
    elif [[ "$domain" =~ ^[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?)*$ ]]; then
        # 普通域名格式正确
        return 0
    else
        echo -e "${RED}错误：域名格式不正确${NC}"
        return 1
    fi
}

# HTTP-01 验证方式申请证书
issue_cert_http() {
    echo -e "${BLUE}使用HTTP-01验证方式申请证书${NC}"
    
    echo -e "${BLUE}域名格式说明：${NC}"
    echo -e "${YELLOW}普通域名：example.com${NC}"
    echo -e "${YELLOW}通配符域名：*.example.com${NC}"
    echo -e "${YELLOW}多个域名：example.com www.example.com${NC}"
    echo -e "${YELLOW}主域名+通配符：example.com *.example.com${NC}"
    echo ""
    echo -e "${BLUE}请选择申请方式：${NC}"
    echo "1) 单个域名"
    echo "2) 多个域名"
    echo "3) 主域名+通配符（推荐）"
    read -p "请选择 (1-3): " cert_type
    
    case $cert_type in
        1)
            read -p "请输入域名: " domains
            ;;
        2)
            read -p "请输入域名 (多个域名用空格分隔): " domains
            ;;
        3)
            read -p "请输入主域名 (如: example.com): " main_domain
            if [ -z "$main_domain" ]; then
                echo -e "${RED}主域名不能为空${NC}"
                return 1
            fi
            # 自动生成通配符域名
            wildcard_domain="*.$main_domain"
            domains="$main_domain $wildcard_domain"
            echo -e "${GREEN}将申请证书包含：$domains${NC}"
            ;;
        *)
            echo -e "${RED}无效选择${NC}"
            return 1
            ;;
    esac
    
    if [ -z "$domains" ]; then
        echo -e "${RED}域名不能为空${NC}"
        return 1
    fi
    
    # 验证每个域名
    for domain in $domains; do
        if ! validate_domain "$domain"; then
            return 1
        fi
    done
    
    read -p "请输入网站根目录 (默认: $WEB_ROOT): " web_root
    web_root=${web_root:-$WEB_ROOT}
    
    # 确保网站根目录存在
    mkdir -p "$web_root/.well-known/acme-challenge"
    
    # 申请证书
    "$ACME_DIR/acme.sh" --issue -d $domains --webroot "$web_root" --server "$ACME_SERVER"
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}证书申请成功${NC}"
        show_cert_content $domains
    else
        echo -e "${RED}证书申请失败${NC}"
    fi
}

# DNS-01 验证方式申请证书
issue_cert_dns() {
    echo -e "${BLUE}使用DNS-01验证方式申请证书${NC}"
    
    echo -e "${BLUE}域名格式说明：${NC}"
    echo -e "${YELLOW}普通域名：example.com${NC}"
    echo -e "${YELLOW}通配符域名：*.example.com${NC}"
    echo -e "${YELLOW}多个域名：example.com www.example.com${NC}"
    echo -e "${YELLOW}主域名+通配符：example.com *.example.com${NC}"
    echo ""
    echo -e "${BLUE}请选择申请方式：${NC}"
    echo "1) 单个域名"
    echo "2) 多个域名"
    echo "3) 主域名+通配符（推荐）"
    read -p "请选择 (1-3): " cert_type
    
    case $cert_type in
        1)
            read -p "请输入域名: " domains
            ;;
        2)
            read -p "请输入域名 (多个域名用空格分隔): " domains
            ;;
        3)
            read -p "请输入主域名 (如: example.com): " main_domain
            if [ -z "$main_domain" ]; then
                echo -e "${RED}主域名不能为空${NC}"
                return 1
            fi
            # 自动生成通配符域名
            wildcard_domain="*.$main_domain"
            domains="$main_domain $wildcard_domain"
            echo -e "${GREEN}将申请证书包含：$domains${NC}"
            ;;
        *)
            echo -e "${RED}无效选择${NC}"
            return 1
            ;;
    esac
    
    if [ -z "$domains" ]; then
        echo -e "${RED}域名不能为空${NC}"
        return 1
    fi
    
    # 验证每个域名
    for domain in $domains; do
        if ! validate_domain "$domain"; then
            return 1
        fi
    done
    
    echo "请选择DNS提供商:"
    echo "1) Cloudflare"
    echo "2) Aliyun"
    echo "3) Tencent Cloud"
    echo "4) 手动添加TXT记录"
    echo "5) 显示TXT记录信息"
    read -p "请选择 (1-5): " dns_provider
    
    case $dns_provider in
        1)
            read -p "请输入Cloudflare API Token: " cf_token
            "$ACME_DIR/acme.sh" --issue --dns dns_cf -d $domains --server "$ACME_SERVER" --keylength 2048
            ;;
        2)
            read -p "请输入Aliyun AccessKey ID: " ali_key
            read -p "请输入Aliyun AccessKey Secret: " ali_secret
            export Ali_Key="$ali_key"
            export Ali_Secret="$ali_secret"
            "$ACME_DIR/acme.sh" --issue --dns dns_ali -d $domains --server "$ACME_SERVER" --keylength 2048
            ;;
        3)
            read -p "请输入腾讯云 SecretId: " tencent_id
            read -p "请输入腾讯云 SecretKey: " tencent_key
            export TENCENTCLOUD_SECRETID="$tencent_id"
            export TENCENTCLOUD_SECRETKEY="$tencent_key"
            "$ACME_DIR/acme.sh" --issue --dns dns_tencent -d $domains --server "$ACME_SERVER" --keylength 2048
            ;;
        4)
            echo -e "${YELLOW}手动DNS验证模式${NC}"
            echo ""
            
            # 检查是否已存在证书，如果存在则先删除
            local domain=$(echo $domains | awk '{print $1}')
            if [ -d "$ACME_DIR/$domain" ]; then
                echo -e "${YELLOW}检测到已存在证书，正在删除...${NC}"
                "$ACME_DIR/acme.sh" --remove -d $domains --server "$ACME_SERVER" 2>/dev/null
                echo -e "${GREEN}旧证书已删除${NC}"
                echo ""
            fi
            
            echo -e "${BLUE}正在获取TXT记录值...${NC}"
            
            # 运行acme.sh获取TXT记录值（强制重新申请）
            local temp_output=$(mktemp)
            "$ACME_DIR/acme.sh" --issue --dns -d $domains --server "$ACME_SERVER" --keylength 2048 --yes-I-know-dns-manual-mode-enough-go-ahead-please --force 2>&1 | tee "$temp_output"
            
            # 提取TXT记录值
            local txt_value=""
            local domain_name=$(echo $domains | awk '{print $1}')
            
            # 尝试多种方式提取TXT记录值
            txt_value=$(grep "TXT value:" "$temp_output" | cut -d"'" -f2)
            if [ -z "$txt_value" ]; then
                txt_value=$(grep "TXT value:" "$temp_output" | sed 's/.*TXT value: //' | tr -d "'")
            fi
            if [ -z "$txt_value" ]; then
                txt_value=$(grep "TXT value:" "$temp_output" | sed 's/.*TXT value: //')
            fi
            if [ -z "$txt_value" ]; then
                txt_value=$(grep "TXT value" "$temp_output" | tail -1 | sed 's/.*TXT value: //')
            fi
            
            # 如果仍然没有找到TXT记录值，显示调试信息
            if [ -z "$txt_value" ]; then
                echo -e "${RED}警告：无法提取TXT记录值${NC}"
                echo -e "${YELLOW}请检查acme.sh输出中是否包含TXT记录信息${NC}"
                echo ""
                echo -e "${BLUE}调试信息：${NC}"
                grep -i "txt" "$temp_output" || echo "未找到TXT相关信息"
                echo ""
            fi
            
            echo ""
            if [ -n "$txt_value" ]; then
                echo -e "${BLUE}添加以下TXT记录信息：${NC}"
                echo "================================"
                echo -e "${GREEN}记录名称: _acme-challenge${NC}"
                echo -e "${GREEN}记录类型: TXT${NC}"
                echo -e "${GREEN}记录值: $txt_value${NC}"
                echo -e "${GREEN}完整域名: _acme-challenge.$domain_name${NC}"
                echo "================================"
            else
                echo -e "${RED}未能获取TXT记录值${NC}"
                echo -e "${YELLOW}可能的原因：${NC}"
                echo "1. 域名已经被验证过，acme.sh跳过了DNS验证"
                echo "2. 证书申请过程中出现错误"
                echo "3. acme.sh输出格式发生变化"
                echo ""
                echo -e "${BLUE}建议操作：${NC}"
                echo "1. 检查acme.sh的完整输出信息"
                echo "2. 如果证书已成功生成，可以直接使用"
                echo "3. 如需重新验证，请先删除现有证书"
                echo ""
            fi
            echo ""
            echo -e "${YELLOW}操作步骤：${NC}"
            echo "1. 登录DNS管理面板"
            echo "2. 添加上述TXT记录"
            echo "3. 等待DNS生效（1-5分钟）"
            echo "4. 使用验证命令检查记录是否生效"
            echo ""
            echo -e "${BLUE}验证命令:${NC}"
            echo "nslookup -type=txt _acme-challenge.$domain_name"
            echo ""
            
            # 清理临时文件
            rm -f "$temp_output"
            
            read -p "DNS记录添加并生效后，按回车继续..."
            
            # 继续验证并生成证书
            echo -e "${BLUE}正在验证DNS记录并生成证书...${NC}"
            "$ACME_DIR/acme.sh" --renew -d $domains --server "$ACME_SERVER" --yes-I-know-dns-manual-mode-enough-go-ahead-please --force
            
            if [ $? -eq 0 ]; then
                echo -e "${GREEN}证书申请成功${NC}"
                show_cert_content $domains
                return 0
            else
                echo -e "${RED}证书申请失败${NC}"
                return 1
            fi
            ;;
        5)
            show_dns_txt_info $domains
            return 0
            ;;
        *)
            echo -e "${RED}无效选择${NC}"
            return 1
            ;;
    esac
    
    # 对于自动DNS验证方式，在这里显示证书内容
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}证书申请成功${NC}"
        show_cert_content $domains
    else
        echo -e "${RED}证书申请失败${NC}"
    fi
}

# 安装证书
install_cert() {
    local domains=$1
    local domain=$(echo $domains | awk '{print $1}')
    
    echo -e "${BLUE}正在安装证书...${NC}"
    
    read -p "请输入证书安装目录 (默认: $CERT_DIR): " cert_dir
    cert_dir=${cert_dir:-$CERT_DIR}
    
    read -p "请输入私钥安装目录 (默认: $KEY_DIR): " key_dir
    key_dir=${key_dir:-$KEY_DIR}
    
    # 创建目录
    mkdir -p "$cert_dir" "$key_dir"
    
    # 安装证书
    "$ACME_DIR/acme.sh" --install-cert -d $domain \
        --cert-file "$cert_dir/$domain.crt" \
        --key-file "$key_dir/$domain.key" \
        --fullchain-file "$cert_dir/$domain.fullchain.crt" \
        --reloadcmd "systemctl reload nginx"
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}证书安装成功${NC}"
        echo -e "${BLUE}证书文件位置:${NC}"
        echo -e "  证书: $cert_dir/$domain.crt"
        echo -e "  私钥: $key_dir/$domain.key"
        echo -e "  完整链: $cert_dir/$domain.fullchain.crt"
        
        # 显示PEM格式的私钥和证书
        show_pem_content "$domain" "$cert_dir" "$key_dir"
    else
        echo -e "${RED}证书安装失败${NC}"
    fi
}

# 续期证书
renew_cert() {
    echo -e "${BLUE}续期证书${NC}"
    
    read -p "请输入域名: " domain
    if [ -z "$domain" ]; then
        echo -e "${RED}域名不能为空${NC}"
        return 1
    fi
    
    "$ACME_DIR/acme.sh" --renew -d "$domain" --force
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}证书续期成功${NC}"
    else
        echo -e "${RED}证书续期失败${NC}"
    fi
}

# 查看证书列表
list_certs() {
    echo -e "${BLUE}证书列表:${NC}"
    "$ACME_DIR/acme.sh" --list
}

# 删除证书
remove_cert() {
    echo -e "${BLUE}删除证书${NC}"
    
    read -p "请输入域名: " domain
    if [ -z "$domain" ]; then
        echo -e "${RED}域名不能为空${NC}"
        return 1
    fi
    
    read -p "确认删除证书 $domain? (y/N): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        echo -e "${YELLOW}操作已取消${NC}"
        return 0
    fi
    
    "$ACME_DIR/acme.sh" --remove -d "$domain"
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}证书删除成功${NC}"
    else
        echo -e "${RED}证书删除失败${NC}"
    fi
}

# 设置自动续期
setup_auto_renew() {
    echo -e "${BLUE}设置自动续期${NC}"
    
    # 创建续期脚本
    cat > /etc/cron.daily/renew-ssl << EOF
#!/bin/bash
$ACME_DIR/acme.sh --cron --home $ACME_DIR
EOF
    
    chmod +x /etc/cron.daily/renew-ssl
    
    echo -e "${GREEN}自动续期已设置，每天凌晨2点执行${NC}"
}

# 显示证书内容（不安装）
show_cert_content() {
    local domains=$1
    local domain=$(echo $domains | awk '{print $1}')
    
    echo -e "${BLUE}正在获取证书内容...${NC}"
    
    # 获取acme.sh中的证书文件路径
    local cert_file="$ACME_DIR/$domain/$domain.cer"
    local key_file="$ACME_DIR/$domain/$domain.key"
    local fullchain_file="$ACME_DIR/$domain/fullchain.cer"
    
    echo ""
    echo -e "${BLUE}================================${NC}"
    echo -e "${BLUE}        PEM格式内容${NC}"
    echo -e "${BLUE}================================${NC}"
    echo ""
    
    # 显示私钥
    echo -e "${GREEN}私钥内容 (Private Key):${NC}"
    echo "================================"
    if [ -f "$key_file" ]; then
        cat "$key_file"
    else
        echo -e "${RED}私钥文件不存在: $key_file${NC}"
    fi
    echo "================================"
    echo ""
    
    # 显示证书
    echo -e "${GREEN}证书内容 (Certificate):${NC}"
    echo "================================"
    if [ -f "$cert_file" ]; then
        cat "$cert_file"
    else
        echo -e "${RED}证书文件不存在: $cert_file${NC}"
    fi
    echo "================================"
    echo ""
    
    # 显示完整链证书
    echo -e "${GREEN}完整链证书 (Full Chain):${NC}"
    echo "================================"
    if [ -f "$fullchain_file" ]; then
        cat "$fullchain_file"
    else
        echo -e "${RED}完整链证书文件不存在: $fullchain_file${NC}"
    fi
    echo "================================"
    echo ""
    
    echo -e "${YELLOW}注意：请妥善保管私钥文件，不要泄露给他人${NC}"
    echo -e "${BLUE}证书文件位置:${NC}"
    echo -e "  证书: $cert_file"
    echo -e "  私钥: $key_file"
    echo -e "  完整链: $fullchain_file"
    echo ""
}

# 显示PEM格式的私钥和证书
show_pem_content() {
    local domain=$1
    local cert_dir=$2
    local key_dir=$3
    
    echo ""
    echo -e "${BLUE}================================${NC}"
    echo -e "${BLUE}        PEM格式内容${NC}"
    echo -e "${BLUE}================================${NC}"
    echo ""
    
    # 显示私钥
    echo -e "${GREEN}私钥内容 (Private Key):${NC}"
    echo "================================"
    if [ -f "$key_dir/$domain.key" ]; then
        cat "$key_dir/$domain.key"
    else
        echo -e "${RED}私钥文件不存在${NC}"
    fi
    echo "================================"
    echo ""
    
    # 显示证书
    echo -e "${GREEN}证书内容 (Certificate):${NC}"
    echo "================================"
    if [ -f "$cert_dir/$domain.crt" ]; then
        cat "$cert_dir/$domain.crt"
    else
        echo -e "${RED}证书文件不存在${NC}"
    fi
    echo "================================"
    echo ""
    
    # 显示完整链证书
    echo -e "${GREEN}完整链证书 (Full Chain):${NC}"
    echo "================================"
    if [ -f "$cert_dir/$domain.fullchain.crt" ]; then
        cat "$cert_dir/$domain.fullchain.crt"
    else
        echo -e "${RED}完整链证书文件不存在${NC}"
    fi
    echo "================================"
    echo ""
    
    echo -e "${YELLOW}注意：请妥善保管私钥文件，不要泄露给他人${NC}"
    echo ""
}

# 修复邮箱配置
fix_email() {
    echo -e "${BLUE}修复邮箱配置${NC}"
    
    if [ ! -f "$ACME_DIR/account.conf" ]; then
        echo -e "${RED}未找到账户配置文件${NC}"
        return 1
    fi
    
    echo -e "${YELLOW}当前账户配置:${NC}"
    cat "$ACME_DIR/account.conf"
    echo ""
    
    read -p "请输入新的邮箱地址: " new_email
    if [ -z "$new_email" ]; then
        echo -e "${RED}邮箱地址不能为空${NC}"
        return 1
    fi
    
    # 备份原配置
    cp "$ACME_DIR/account.conf" "$ACME_DIR/account.conf.backup"
    
    # 更新邮箱
    sed -i "s/ACCOUNT_EMAIL=.*/ACCOUNT_EMAIL='$new_email'/" "$ACME_DIR/account.conf"
    
    echo -e "${GREEN}邮箱已更新为: $new_email${NC}"
    echo -e "${BLUE}现在可以尝试重新注册账户${NC}"
}

# 清理配置
clean_config() {
    echo -e "${YELLOW}清理acme.sh配置${NC}"
    echo -e "${RED}警告：此操作将删除所有acme.sh配置和证书${NC}"
    read -p "确认清理？(y/N): " confirm
    if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
        echo -e "${YELLOW}操作已取消${NC}"
        return 0
    fi
    
    # 停止acme.sh服务
    if [ -f "$ACME_DIR/acme.sh" ]; then
        "$ACME_DIR/acme.sh" --uninstall 2>/dev/null
    fi
    
    # 删除acme.sh目录
    rm -rf "$ACME_DIR"
    
    # 删除cron任务
    crontab -l 2>/dev/null | grep -v "acme.sh" | crontab -
    
    echo -e "${GREEN}配置清理完成${NC}"
    echo -e "${BLUE}现在可以重新安装acme.sh${NC}"
}

# 显示DNS TXT记录信息
show_dns_txt_info() {
    local domains=$1
    echo -e "${BLUE}DNS TXT记录添加指南${NC}"
    echo "================================"
    echo -e "${YELLOW}对于域名: $domains${NC}"
    echo ""
    echo -e "${GREEN}需要添加的TXT记录：${NC}"
    echo "记录名称: _acme-challenge"
    echo "记录类型: TXT"
    echo "记录值: 需要从acme.sh获取"
    echo ""
    echo -e "${BLUE}添加步骤：${NC}"
    echo "1. 登录您的DNS管理面板"
    echo "2. 找到域名 $domains 的DNS设置"
    echo "3. 添加新的TXT记录"
    echo "4. 记录名称填写: _acme-challenge"
    echo "5. 记录类型选择: TXT"
    echo "6. 记录值将在acme.sh运行时显示"
    echo ""
    echo -e "${YELLOW}注意事项：${NC}"
    echo "- 添加记录后需要等待几分钟让DNS生效"
    echo "- 可以使用 nslookup 或 dig 命令验证记录是否生效"
    echo "- 验证命令: nslookup -type=txt _acme-challenge.$domains"
    echo ""
    read -p "按回车返回..."
}

# 测试证书
test_cert() {
    echo -e "${BLUE}测试证书${NC}"
    
    read -p "请输入域名: " domain
    if [ -z "$domain" ]; then
        echo -e "${RED}域名不能为空${NC}"
        return 1
    fi
    
    read -p "请输入证书文件路径: " cert_file
    if [ -z "$cert_file" ]; then
        cert_file="$CERT_DIR/$domain.crt"
    fi
    
    if [ ! -f "$cert_file" ]; then
        echo -e "${RED}证书文件不存在: $cert_file${NC}"
        return 1
    fi
    
    echo -e "${BLUE}证书信息:${NC}"
    openssl x509 -in "$cert_file" -text -noout | grep -E "(Subject:|Issuer:|Not Before|Not After|DNS:)"
}

# 主菜单
main_menu() {
    while true; do
        clear
        echo " ===================================="
        echo "      ACME 证书申请管理"
        echo " ————————————————————————————————————"
        echo " |0| 退出脚本     |"
        echo " ----------------"
        echo " |1| 安装依赖     |"
        echo " ----------------"
        echo " |2| 安装 acme.sh |"
        echo " ----------------"
        echo " |3| 注册账户     |"
        echo " ----------------"
        echo " |4| HTTP验证申请 |"
        echo " ----------------"
        echo " |5| DNS验证申请  |"
        echo " ----------------"
        echo " |6| 续期证书     |"
        echo " ----------------"
        echo " |7| 查看证书列表 |"
        echo " ----------------"
        echo " |8| 删除证书     |"
        echo " ----------------"
        echo " |9| 设置自动续期 |"
        echo " ----------------"
        echo " |10| 测试证书    |"
        echo " ----------------"
        echo " |11| 清理配置    |"
        echo " ----------------"
        echo " |12| 修复邮箱    |"
        echo " ===================================="
        echo " 1118论坛安全审核 1118luntan.top"
        echo " ===================================="
        read -p "请输入您的选择 (0-12): " choice

        case $choice in
            0)
                echo -e "${GREEN}退出脚本。${NC}"
                exit 0
                ;;
            1)
                install_dependencies
                ;;
            2)
                install_acme
                ;;
            3)
                register_account
                ;;
            4)
                issue_cert_http
                ;;
            5)
                issue_cert_dns
                ;;
            6)
                renew_cert
                ;;
            7)
                list_certs
                ;;
            8)
                remove_cert
                ;;
            9)
                setup_auto_renew
                ;;
            10)
                test_cert
                ;;
            11)
                clean_config
                ;;
            12)
                fix_email
                ;;
            *)
                echo -e "${RED}无效的选择，请重新输入。${NC}"
                ;;
        esac

        # 按任意键返回菜单
        read -p "按任意键返回菜单..."
    done
}

# 主程序
main() {
    check_root
    detect_system
    main_menu
}

# 运行主程序
main
