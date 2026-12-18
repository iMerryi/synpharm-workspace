#!/usr/bin/env bash
# =============================================================================
# apply-migrations.sh —— 给「已有数据卷」补齐后加的 SQL
#
# 为什么需要它：
#   MySQL 官方镜像只在 /var/lib/mysql 为空时执行 /docker-entrypoint-initdb.d。
#   已经部署过的环境（数据卷非空）永远不会再跑新加的 sql/ 脚本，表现为：
#     · 新表不存在 → 接口 500（如 candidate_prediction）
#     · 数据修复脚本没跑 → 页面仍是乱码
#
# 做法：
#   按 sql/migrations.manifest 的顺序执行脚本，文件名 + 内容 sha256 前 16 位
#   记录在 synpharm_core.schema_migration_log：
#     · 没跑过        → 执行并登记
#     · 跑过且内容没变 → SKIP
#     · 跑过但内容改了 → 重跑（脚本必须是幂等的）
#
# 用法：
#   容器内（compose 的 migrate 服务）：
#     sh /scripts/apply-migrations.sh
#   宿主机（手工排障）：
#     MYSQL_HOST=127.0.0.1 MYSQL_ROOT_PASSWORD=*** bash scripts/apply-migrations.sh
#     MYSQL_ROOT_PASSWORD=*** bash scripts/apply-migrations.sh --dry-run
#     MYSQL_ROOT_PASSWORD=*** bash scripts/apply-migrations.sh --force
#
# 退出码：0 全部成功；非 0 表示有脚本缺失或执行失败（compose 会因此挡住 core 启动）
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SQL_DIR="${SQL_DIR:-$SCRIPT_DIR/../sql}"
MANIFEST="${MANIFEST:-$SQL_DIR/migrations.manifest}"

DB_NAME="${MYSQL_DATABASE:-synpharm_core}"
DB_HOST="${MYSQL_HOST:-}"
DB_PORT="${MYSQL_PORT:-3306}"
DB_USER="${MYSQL_ROOT_USER:-root}"
DB_PASS="${MYSQL_ROOT_PASSWORD:-}"
CONTAINER="${MYSQL_CONTAINER:-synpharm-mysql}"

FORCE=0
DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    --force)   FORCE=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h|--help)
      sed -n '2,30p' "$0"
      exit 0
      ;;
    *)
      echo "未知参数: $arg" >&2
      exit 2
      ;;
  esac
done

if [ ! -f "$MANIFEST" ]; then
  echo "找不到清单: $MANIFEST" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# 执行入口：容器内直连 mysql；宿主机默认 docker exec 进 mysql 容器
# ---------------------------------------------------------------------------
if [ -n "$DB_HOST" ]; then
  mysql_exec() {
    mysql -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -p"$DB_PASS" \
      --default-character-set=utf8mb4 "$@"
  }
  MODE="host $DB_HOST:$DB_PORT"
else
  mysql_exec() {
    docker exec -i -e MYSQL_PWD="$DB_PASS" "$CONTAINER" \
      mysql -u"$DB_USER" --default-character-set=utf8mb4 "$@"
  }
  MODE="docker exec $CONTAINER"
fi

checksum() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -c1-16
  else
    shasum -a 256 "$1" | cut -c1-16
  fi
}

echo "== 迁移检查 =="
echo "模式     : $MODE"
echo "SQL 目录 : $SQL_DIR"
echo "清单     : $MANIFEST"
echo "目标库   : $DB_NAME"
[ "$DRY_RUN" -eq 1 ] && echo "性质     : dry-run（只打印，不执行）"
echo

# 登记表由脚本自己建，避免「登记表本身也要登记」的鸡生蛋问题
mysql_exec -e "
CREATE TABLE IF NOT EXISTS \`$DB_NAME\`.\`schema_migration_log\` (
  \`script_name\` varchar(128) NOT NULL COMMENT '清单里的文件名',
  \`checksum\`    char(16)     NOT NULL COMMENT '脚本内容 sha256 前 16 位',
  \`applied_at\`  datetime     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  \`applied_by\`  varchar(64)  DEFAULT NULL COMMENT 'hostname 或容器标识',
  PRIMARY KEY (\`script_name\`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
COMMENT='后加迁移脚本执行登记（见 sql/migrations.manifest）';"

APPLIED=0
SKIPPED=0
FAILED=0

while IFS= read -r raw_line || [ -n "$raw_line" ]; do
  file="$(printf '%s' "$raw_line" | sed -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  [ -z "$file" ] && continue

  path="$SQL_DIR/$file"
  if [ ! -f "$path" ]; then
    echo "[MISSING] $file  （清单登记了但文件不存在）"
    FAILED=$((FAILED + 1))
    continue
  fi

  sum="$(checksum "$path")"
  recorded="$(mysql_exec -N -B -e \
    "SELECT checksum FROM \`$DB_NAME\`.\`schema_migration_log\` WHERE script_name='$file' LIMIT 1;" 2>/dev/null || true)"

  if [ "$recorded" = "$sum" ] && [ "$FORCE" -eq 0 ]; then
    echo "[SKIP   ] $file  (checksum $sum)"
    SKIPPED=$((SKIPPED + 1))
    continue
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[WOULD  ] $file  (checksum $sum)"
    continue
  fi

  echo "[APPLY  ] $file  (checksum $sum)"
  if mysql_exec -D "$DB_NAME" < "$path"; then
    # 注意：MySQL 没有 HOSTNAME() 内置函数，写错会被当成「未选库下的存储函数」而报 1046
    mysql_exec -e "
      INSERT INTO \`$DB_NAME\`.\`schema_migration_log\` (script_name, checksum, applied_by)
      VALUES ('$file', '$sum', CONCAT('migrate@', SUBSTRING_INDEX(@@hostname, '.', 1)))
      ON DUPLICATE KEY UPDATE checksum=VALUES(checksum), applied_at=CURRENT_TIMESTAMP;"
    echo "[OK     ] $file"
    APPLIED=$((APPLIED + 1))
  else
    echo "[FAIL   ] $file" >&2
    FAILED=$((FAILED + 1))
  fi
done < "$MANIFEST"

echo
echo "== 结果：APPLY $APPLIED / SKIP $SKIPPED / FAIL $FAILED =="

if [ "$FAILED" -gt 0 ]; then
  echo "存在失败项，请先修复再启动业务服务（core 会等待本服务成功）" >&2
  exit 1
fi
