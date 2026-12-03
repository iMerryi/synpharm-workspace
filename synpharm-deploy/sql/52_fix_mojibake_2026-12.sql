-- =============================================================================
-- 52_fix_mojibake_2026-12.sql
--
-- 修复「库页面」等位置可见的双重编码乱码（2026-12-02）。
--
-- 现象：公共库标题、数据集名、标签、分子形式/作用机制等显示为
--       `å…¬å…±é¶ç¹åº“`、`å¿ƒè¡€ç®¡` 这类字符。
-- 成因：写入时把 UTF-8 字节按 latin1/cp1252 又存了一遍（与 45 号脚本同源）。
--
-- 判据（三条同时满足才动，避免把好数据写坏）：
--   ① 按 latin1 → binary → utf8mb4 还原后与原值字节不同；
--   ② 还原结果里没有 '?'（正确中文做这个转换会退化成 `???`）；
--   ③ 原值字节里确实含双重编码的前导字节（ä å æ ç è é 的 UTF-8 编码）。
--
-- ⚠ 不要对 metric_definition.unit 套用本规则：
--    `Å²`（埃的平方）会被错误还原成 `Ų`，字典里的 `条`/`个` 会变成 `?`。
--    该列已人工确认无乱码，故本脚本不碰它。
--
-- 幂等：第二次执行时条件①不再成立，等于空转。
-- 执行：root + `--default-character-set=utf8mb4`。
-- =============================================================================

USE synpharm_core;

-- -----------------------------------------------------------------------------
-- 1. 库数据集：名称 + 描述
-- -----------------------------------------------------------------------------
UPDATE library_dataset
SET name = CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4)
WHERE name IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) AS BINARY)
        <> CAST(name AS BINARY)
  AND CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
  AND (
        LOCATE(UNHEX('C3A4'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A5'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A6'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A7'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A8'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A9'), CAST(name AS BINARY)) > 0
      );

UPDATE library_dataset
SET description = CONVERT(CAST(CONVERT(description USING latin1) AS BINARY) USING utf8mb4)
WHERE description IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(description USING latin1) AS BINARY) USING utf8mb4) AS BINARY)
        <> CAST(description AS BINARY)
  AND CONVERT(CAST(CONVERT(description USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
  AND (
        LOCATE(UNHEX('C3A4'), CAST(description AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A5'), CAST(description AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A6'), CAST(description AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A7'), CAST(description AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A8'), CAST(description AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A9'), CAST(description AS BINARY)) > 0
      );

-- -----------------------------------------------------------------------------
-- 2. 库标签（左侧筛选、卡片上的小标签都读这里）
-- -----------------------------------------------------------------------------
UPDATE library_tag
SET label = CONVERT(CAST(CONVERT(label USING latin1) AS BINARY) USING utf8mb4)
WHERE label IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(label USING latin1) AS BINARY) USING utf8mb4) AS BINARY)
        <> CAST(label AS BINARY)
  AND CONVERT(CAST(CONVERT(label USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
  AND (
        LOCATE(UNHEX('C3A4'), CAST(label AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A5'), CAST(label AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A6'), CAST(label AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A7'), CAST(label AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A8'), CAST(label AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A9'), CAST(label AS BINARY)) > 0
      );

-- -----------------------------------------------------------------------------
-- 3. 设计字典（分子形式 / 作用机制 / 过滤原因 / 优化目标）
--    项目新建表单的两个下拉、生成页的筛除原因都用这张表
-- -----------------------------------------------------------------------------
UPDATE design_library_item
SET name = CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4)
WHERE name IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) AS BINARY)
        <> CAST(name AS BINARY)
  AND CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
  AND (
        LOCATE(UNHEX('C3A4'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A5'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A6'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A7'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A8'), CAST(name AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A9'), CAST(name AS BINARY)) > 0
      );

-- -----------------------------------------------------------------------------
-- 4. 决策否决规则的人话说明
-- -----------------------------------------------------------------------------
UPDATE decision_veto_rule
SET human_readable = CONVERT(CAST(CONVERT(human_readable USING latin1) AS BINARY) USING utf8mb4)
WHERE human_readable IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(human_readable USING latin1) AS BINARY) USING utf8mb4) AS BINARY)
        <> CAST(human_readable AS BINARY)
  AND CONVERT(CAST(CONVERT(human_readable USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
  AND (
        LOCATE(UNHEX('C3A4'), CAST(human_readable AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A5'), CAST(human_readable AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A6'), CAST(human_readable AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A7'), CAST(human_readable AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A8'), CAST(human_readable AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A9'), CAST(human_readable AS BINARY)) > 0
      );

-- -----------------------------------------------------------------------------
-- 5. 认证库：历史账号昵称（例如内置 admin 显示为 `ç®¡çå‘˜`）
-- -----------------------------------------------------------------------------
UPDATE synpharm_auth.sys_user
SET nickname = CONVERT(CAST(CONVERT(nickname USING latin1) AS BINARY) USING utf8mb4)
WHERE nickname IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(nickname USING latin1) AS BINARY) USING utf8mb4) AS BINARY)
        <> CAST(nickname AS BINARY)
  AND CONVERT(CAST(CONVERT(nickname USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
  AND (
        LOCATE(UNHEX('C3A4'), CAST(nickname AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A5'), CAST(nickname AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A6'), CAST(nickname AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A7'), CAST(nickname AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A8'), CAST(nickname AS BINARY)) > 0
     OR LOCATE(UNHEX('C3A9'), CAST(nickname AS BINARY)) > 0
      );

-- -----------------------------------------------------------------------------
-- 6. 自检：下列计数应全部为 0
-- -----------------------------------------------------------------------------
SELECT 'library_dataset.name' AS item, COUNT(*) AS remaining
FROM library_dataset
WHERE name IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) AS BINARY) <> CAST(name AS BINARY)
  AND CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
UNION ALL
SELECT 'library_dataset.description', COUNT(*) FROM library_dataset
WHERE description IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(description USING latin1) AS BINARY) USING utf8mb4) AS BINARY) <> CAST(description AS BINARY)
  AND CONVERT(CAST(CONVERT(description USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
UNION ALL
SELECT 'library_tag.label', COUNT(*) FROM library_tag
WHERE label IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(label USING latin1) AS BINARY) USING utf8mb4) AS BINARY) <> CAST(label AS BINARY)
  AND CONVERT(CAST(CONVERT(label USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
UNION ALL
SELECT 'design_library_item.name', COUNT(*) FROM design_library_item
WHERE name IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) AS BINARY) <> CAST(name AS BINARY)
  AND CONVERT(CAST(CONVERT(name USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
UNION ALL
SELECT 'decision_veto_rule.human_readable', COUNT(*) FROM decision_veto_rule
WHERE human_readable IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(human_readable USING latin1) AS BINARY) USING utf8mb4) AS BINARY) <> CAST(human_readable AS BINARY)
  AND CONVERT(CAST(CONVERT(human_readable USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%'
UNION ALL
SELECT 'auth.sys_user.nickname', COUNT(*) FROM synpharm_auth.sys_user
WHERE nickname IS NOT NULL
  AND CAST(CONVERT(CAST(CONVERT(nickname USING latin1) AS BINARY) USING utf8mb4) AS BINARY) <> CAST(nickname AS BINARY)
  AND CONVERT(CAST(CONVERT(nickname USING latin1) AS BINARY) USING utf8mb4) NOT LIKE '%?%';
