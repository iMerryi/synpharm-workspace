-- =============================================
-- 设计域 · 评估指标 ← 预测域结论 的取数口径
-- 版本：v1.0  依赖：22_metric_definition.sql、50_candidate_prediction.sql
-- 来源：README「已知边界」——评级跨域打通
--
-- 为什么要有这张表：
--   评估冻结原先只算理化指标，权重覆盖率卡在 33.3%（小分子 10 个指标只算出 4 个）。
--   其中 DTI_CONFIDENCE / DDI_PROBABILITY 的语义本来就是预测域的产物。
--   把「哪个指标取预测域哪个算法的哪个字段」写进表而不是写进代码，是为了让它可解释、可关停：
--     · 取不到 → 不填 0，进 missingMetrics；
--     · 取到了 → note 里写明 realness（REAL / SIMULATED），答辩时能追到来源。
--
-- 刻意不登记的两个指标（不要为了凑覆盖率往里塞）：
--   · VINA_AFFINITY  —— 需要对接引擎（vina）实际打分，当前未部署；DTI 分类模型没有回归亲和力，
--                        把它的 binding_affinity 挪用过来等于换了一个口径。
--   · SELECTIVITY_INDEX —— 需要主靶点 vs 反靶点两次 DTI，当前灌库数据里没有反靶点预测。
-- =============================================
USE synpharm_core;

CREATE TABLE IF NOT EXISTS metric_prediction_source (
    id          BIGINT PRIMARY KEY AUTO_INCREMENT,
    metric_code VARCHAR(40)  NOT NULL COMMENT 'metric_definition.metric_code',
    algo_type   VARCHAR(16)  NOT NULL COMMENT 'DTI/PPI/DDI：去预测域取哪一类结论',
    value_field VARCHAR(32)  NOT NULL COMMENT 'CONFIDENCE_SCORE / BINDING_AFFINITY：取哪个字段',
    realness    VARCHAR(16)  NOT NULL DEFAULT 'REAL' COMMENT 'REAL 实算 / SIMULATED 模拟',
    note        VARCHAR(300) NOT NULL COMMENT '写进 scores[].note 的来源口径',
    enabled     TINYINT      NOT NULL DEFAULT 1,
    deleted     TINYINT      NOT NULL DEFAULT 0 COMMENT '逻辑删除：0未删除 1已删除',
    created_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    UNIQUE KEY uk_metric_prediction_metric (metric_code),
    KEY idx_algo_type (algo_type)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='评估指标 ← 预测域结论 的取数口径';

INSERT INTO metric_prediction_source
  (metric_code, algo_type, value_field, realness, note)
VALUES
  ('DTI_CONFIDENCE',  'DTI', 'CONFIDENCE_SCORE', 'REAL',
   'DTI 预测置信度（KAN-MoDTI 实算；取该候选最近一次 DTI 结论，优先靶点与主靶点一致的记录）'),
  ('DDI_PROBABILITY', 'DDI', 'CONFIDENCE_SCORE', 'REAL',
   'DDI 相互作用概率（DDI-LLM 实算；仅覆盖受试药物白名单内的药物对）')
ON DUPLICATE KEY UPDATE
  algo_type   = VALUES(algo_type),
  value_field = VALUES(value_field),
  realness    = VALUES(realness),
  note        = VALUES(note),
  enabled     = 1,
  deleted     = 0;
