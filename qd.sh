#!/usr/bin/env bash
set -euo pipefail

# 固定配置（可按需改）
SERVICE_NAME="brook-autostart"        # 生成的 systemd 服务名
RUN_USER="root"                       # 以哪个用户运行
WORKDIR="/root"                       # 工作目录
STARTUP_SCRIPT="/root/startup-commands.sh"
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"

if [[ $EUID -ne 0 ]]; then
  echo "请用 root 运行：sudo $0"
  exit 1
fi

echo "=== 开机自启动配置（互交）==="
echo "选择模式："
echo "  1) 单条命令"
echo "  2) 多条命令"
read -r -p "请输入 1 或 2: " MODE
case "${MODE}" in
  1) COUNT=1 ;;
  2)
     while true; do
       read -r -p "你要添加几条命令（正整数）: " COUNT
       [[ "$COUNT" =~ ^[1-9][0-9]*$ ]] && break
       echo "请输入正整数。"
     done
     ;;
  *) echo "输入无效，退出。"; exit 1 ;;
esac

declare -a CMDS=()
for ((i=1; i<=COUNT; i++)); do
  read -r -p "请输入第 ${i} 条命令: " CMD
  if [[ -z "${CMD}" ]]; then
    echo "第 ${i} 条为空，退出。"; exit 1
  fi
  CMDS+=("$CMD")
done

echo
echo "====== 你输入的命令清单 ======"
for i in "${!CMDS[@]}"; do
  printf "%2d) %s\n" "$((i+1))" "${CMDS[$i]}"
done
echo "================================"
read -r -p "确认生成并安装自启动？(y/N): " OK
[[ "${OK:-N}" =~ ^[yY]$ ]] || { echo "已取消。"; exit 0; }

echo "[1/3] 生成启动脚本: $STARTUP_SCRIPT"
cat > "$STARTUP_SCRIPT" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
# 本脚本由交互安装器自动生成
EOF

# 逐条写入，后台运行；使用 bash -lc 以支持别名/环境
{
  for c in "${CMDS[@]}"; do
    # 安全转义整条命令
    printf "nohup bash -lc %q >/dev/null 2>&1 &\n" "$c"
  done
} >> "$STARTUP_SCRIPT"

chmod +x "$STARTUP_SCRIPT"

echo "[2/3] 生成 systemd 服务: $SERVICE_FILE"
cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Autostart commands (interactive)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=$RUN_USER
WorkingDirectory=$WORKDIR
ExecStart=$STARTUP_SCRIPT
Restart=always
RestartSec=2
StandardOutput=null
StandardError=null

[Install]
WantedBy=multi-user.target
EOF

echo "[3/3] 启用并启动服务: ${SERVICE_NAME}.service"
systemctl daemon-reload
systemctl enable "$SERVICE_NAME"
systemctl restart "$SERVICE_NAME"

echo
echo "✅ 已完成。管理命令："
echo "  systemctl status ${SERVICE_NAME}"
echo "  systemctl restart ${SERVICE_NAME}"
echo "  systemctl stop ${SERVICE_NAME}"
