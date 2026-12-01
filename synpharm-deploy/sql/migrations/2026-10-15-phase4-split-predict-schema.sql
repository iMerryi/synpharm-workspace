-- =============================================================================
-- 阶段 4：把预测域 10 张表从 synpharm 拆到 synpharm_predict
-- 日期：2026-10-15
--
-- 背景：拆分铁律 R2 要求「每服务独占自己的 schema、禁止跨服务外键」。预测域归
-- synpharm-predict，因此这 10 张表必须从单体库 synpharm 迁出：
--   predict_task / predict_result / user_favorite / batch_task / batch_task_item
--   / ddi_supported_drug / agent_session / agent_step / agent_report / tool_invocation_log
--
-- 与 2A(design) / 3(asset) / 5(platform) 的关键不同 —— **本次是非破坏性的**：
--   预测域是唯一「单体已有实现、且正在对外服务」的域。只要表还留在 synpharm，
--   单体就仍能提供 /api/predict/**。因此本脚本**只复制、不删除**：在 synpharm_predict
--   里建出同样的表并灌入当前数据，让待建的 predict 服务能先跑起来、接受端到端验证。
--   等验证通过、网关切流之后，再由 cutover 脚本删除 synpharm 侧的旧表与单体侧代码。
--
-- 外键（本域最省事的一点）：涉及的表间外键**全部在域内** ——
--   predict_result.task_id            -> predict_task
--   user_favorite.result_id           -> predict_result
--   batch_task_item.batch_id          -> batch_task
--   batch_task_item.result_id         -> predict_result
--   agent_step.session_id             -> agent_session
--   agent_report.session_id           -> agent_session
--   tool_invocation_log.session_id    -> agent_session
--   tool_invocation_log.step_id       -> agent_step
--   10 张表整体搬迁后仍在同一个 schema 内，所以这 8 条**全部保留**，无需降级为普通列。
--   这与阶段 5 的 design_tool 恰好相反：那 2 条是「同库时合法、一搬迁就违规」。
--
-- 阶段 1 已清掉的历史包袱：predict_task / predict_result / user_favorite / batch_task /
--   agent_session 原本各有 1 条指向 synpharm.sys_user 的外键，已在拆 auth 时删除
--   （见 2026-10-14-phase1-split-auth-schema.sql 第 2 节）。现在只剩 user_id 普通列，正确。
--
-- 迁移前置遗留（**属 cutover 阶段，不是本脚本的职责**）：
--   synpharm.design_report 上残留一条 fk_rpt_session -> synpharm.agent_session。
--   它来自「旧 DDL 建好后从未重建」的存量表：34_design_report.sql 早已删掉该外键，
--   但 DDL 改动只影响全新部署，存量表不会自动跟随。两者当下同在 synpharm 所以合法，
--   一旦 agent_session 迁走就会变成悬空引用并挡住删除，故 cutover 前必须先行删除。
--
-- 全新部署（数据卷为空）**不需要**本脚本：届时表的归属见 sql/03_~10_、26_~29_。
-- 本脚本只用于**已存在的库**。
-- 幂等：可重复执行（第 2 节先 DROP 目标表再重建，第 3 节按列重新复制）。
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. 目标 schema 兜底
--    独立账号由 sql/00_create_accounts.sh 创建；口令取自 .env 的 PREDICT_DB_PASSWORD，
--    绝不写进源码。
-- -----------------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS synpharm_predict
  DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 2. 在 synpharm_predict 建表
--
--    DDL 由 `mysqldump --no-data` 从 synpharm 逐表导出，保证与**线上存量表**逐字一致。
--    刻意不手抄 sql/03_ 等源脚本：存量表与源脚本可能已经漂移（例：存量的
--    synpharm.design_report 至今仍带着 fk_rpt_session，而源脚本早已没有它），
--    以线上为准才能保证 predict 服务读到的结构与单体当前读到的一模一样。
--
--    先关外键检查：mysqldump 按表名字母序输出，agent_report / agent_step 会排在
--    agent_session 之前，直接建会因外键指向不存在的表而失败。
-- -----------------------------------------------------------------------------
SET FOREIGN_KEY_CHECKS = 0;

DROP TABLE IF EXISTS synpharm_predict.tool_invocation_log;
DROP TABLE IF EXISTS synpharm_predict.agent_report;
DROP TABLE IF EXISTS synpharm_predict.agent_step;
DROP TABLE IF EXISTS synpharm_predict.agent_session;
DROP TABLE IF EXISTS synpharm_predict.ddi_supported_drug;
DROP TABLE IF EXISTS synpharm_predict.batch_task_item;
DROP TABLE IF EXISTS synpharm_predict.batch_task;
DROP TABLE IF EXISTS synpharm_predict.user_favorite;
DROP TABLE IF EXISTS synpharm_predict.predict_result;
DROP TABLE IF EXISTS synpharm_predict.predict_task;

USE synpharm_predict;

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `predict_task` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '任务ID',
  `task_no` varchar(32) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '任务编号',
  `user_id` bigint NOT NULL COMMENT '用户ID',
  `predict_type` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '预测类型：ppi-蛋白质相互作用 dti-药物靶点相互作用 ddi-药物相互作用',
  `input_type` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '输入类型：smiles/pdb/uniprot/csv',
  `input_value` text COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '输入值',
  `file_url` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '上传文件URL',
  `status` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'pending' COMMENT '状态：pending-待处理 running-进行中 completed-已完成 failed-失败 cancelled-已取消',
  `progress` int NOT NULL DEFAULT '0' COMMENT '进度百分比 0-100',
  `error_message` text COLLATE utf8mb4_unicode_ci COMMENT '错误信息',
  `ai_task_id` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'AI服务任务ID',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `started_at` datetime DEFAULT NULL COMMENT '开始时间',
  `completed_at` datetime DEFAULT NULL COMMENT '完成时间',
  `deleted` tinyint NOT NULL DEFAULT '0' COMMENT '逻辑删除',
  PRIMARY KEY (`id`),
  UNIQUE KEY `task_no` (`task_no`),
  KEY `idx_user_id` (`user_id`),
  KEY `idx_status` (`status`),
  KEY `idx_task_no` (`task_no`),
  KEY `idx_created_at` (`created_at`),
  KEY `idx_predict_type` (`predict_type`)
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='预测任务表';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `predict_result` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '结果ID',
  `result_no` varchar(32) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '结果编号',
  `task_id` bigint NOT NULL COMMENT '任务ID',
  `user_id` bigint NOT NULL COMMENT '用户ID',
  `target_id` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '靶点ID',
  `target_name` varchar(200) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '靶点名称',
  `ligand_smiles` text COLLATE utf8mb4_unicode_ci COMMENT '配体SMILES',
  `binding_affinity` decimal(10,4) DEFAULT NULL COMMENT '结合亲和力',
  `confidence_score` decimal(5,4) DEFAULT NULL COMMENT '置信度 0-1',
  `confidence_level` varchar(10) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '置信等级：high/medium/low',
  `prediction_data` json DEFAULT NULL COMMENT '完整预测数据',
  `interactions` json DEFAULT NULL COMMENT '相互作用详情JSON',
  `dataset_source` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '数据集来源',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `deleted` tinyint NOT NULL DEFAULT '0' COMMENT '逻辑删除',
  PRIMARY KEY (`id`),
  UNIQUE KEY `result_no` (`result_no`),
  KEY `idx_task_id` (`task_id`),
  KEY `idx_user_id` (`user_id`),
  KEY `idx_result_no` (`result_no`),
  KEY `idx_confidence` (`confidence_score`),
  KEY `idx_target_id` (`target_id`),
  KEY `idx_created_at` (`created_at`),
  CONSTRAINT `predict_result_ibfk_1` FOREIGN KEY (`task_id`) REFERENCES `predict_task` (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='预测结果表';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `user_favorite` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '收藏ID',
  `user_id` bigint NOT NULL COMMENT '用户ID',
  `result_id` bigint NOT NULL COMMENT '结果ID',
  `note` text COLLATE utf8mb4_unicode_ci COMMENT '备注',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `deleted` tinyint NOT NULL DEFAULT '0' COMMENT '逻辑删除',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_result` (`user_id`,`result_id`),
  KEY `idx_user_id` (`user_id`),
  KEY `idx_result_id` (`result_id`),
  CONSTRAINT `user_favorite_ibfk_2` FOREIGN KEY (`result_id`) REFERENCES `predict_result` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='用户收藏表';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `batch_task` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `batch_id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '唯一批次ID (UUID)',
  `user_id` bigint NOT NULL COMMENT '关联用户ID',
  `file_path` varchar(255) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '原始CSV文件存储路径',
  `total_count` int NOT NULL DEFAULT '0' COMMENT '总数据条数',
  `success_count` int NOT NULL DEFAULT '0' COMMENT '成功处理条数',
  `fail_count` int NOT NULL DEFAULT '0' COMMENT '失败条数',
  `progress` decimal(5,2) NOT NULL DEFAULT '0.00' COMMENT '当前进度 (0.00-100.00)',
  `status` tinyint NOT NULL DEFAULT '0' COMMENT '0:PENDING, 1:PROCESSING, 2:SUCCESS, 3:FAIL',
  `algo_type` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT '' COMMENT '算法类型 DTI/PPI/DDI',
  `result_url` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '结果文件下载地址',
  `error_msg` text COLLATE utf8mb4_unicode_ci COMMENT '批次级错误信息',
  `create_time` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `update_time` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `deleted` tinyint NOT NULL DEFAULT '0' COMMENT '逻辑删除：0未删除 1已删除',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_batch_id` (`batch_id`),
  KEY `idx_user_id` (`user_id`),
  KEY `idx_status` (`status`),
  KEY `idx_create_time` (`create_time`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='批次任务表';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `batch_task_item` (
  `id` bigint NOT NULL AUTO_INCREMENT COMMENT '主键ID',
  `batch_id` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '批次IDï¼ˆbatch_task.batch_idï¼‰',
  `row_number` int NOT NULL COMMENT 'CSV行号（从1开始）',
  `input_value` text COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '该行原始输入',
  `status` tinyint NOT NULL DEFAULT '0' COMMENT '0:PENDING, 1:PROCESSING, 2:SUCCESS, 3:FAIL',
  `result_id` bigint DEFAULT NULL COMMENT '成功行关联的预测结果IDï¼ˆpredict_result.idï¼‰',
  `error_code` varchar(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '字符串错误码（如 INVALID_SMILES / SEQUENCE_TOO_SHORTï¼‰',
  `error_message` text COLLATE utf8mb4_unicode_ci COMMENT '行级错误信息',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT '创建时间',
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT '更新时间',
  `deleted` tinyint NOT NULL DEFAULT '0' COMMENT '逻辑删除：0未删除 1已删除',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_batch_row` (`batch_id`,`row_number`),
  KEY `idx_batch_id` (`batch_id`),
  KEY `idx_result_id` (`result_id`),
  CONSTRAINT `batch_task_item_ibfk_1` FOREIGN KEY (`batch_id`) REFERENCES `batch_task` (`batch_id`),
  CONSTRAINT `batch_task_item_ibfk_2` FOREIGN KEY (`result_id`) REFERENCES `predict_result` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='批量任务明细表';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ddi_supported_drug` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `drugbank_id` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'DrugBank IDï¼ŒDDI 模型图内节点标识',
  `drug_name` varchar(255) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '药物名称',
  `smiles` varchar(1500) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '原始 SMILES（展示用）',
  `smiles_hash` char(64) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '规范化 SMILES 的 SHA-256，用于反查',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_drugbank_id` (`drugbank_id`),
  KEY `idx_smiles_hash` (`smiles_hash`),
  KEY `idx_drug_name` (`drug_name`)
) ENGINE=InnoDB AUTO_INCREMENT=1324 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='DDI-LLM 支持的药物白名单（转导式模型能力边界）';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `agent_session` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `session_no` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '会话编号 A+yyMMddHHmmss+随机',
  `user_id` bigint NOT NULL COMMENT '归属用户',
  `goal` varchar(1000) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '用户原始目标（自然语言）',
  `input_json` text COLLATE utf8mb4_unicode_ci COMMENT '结构化输入（SMILES/序列等）',
  `run_mode` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'ONLINE' COMMENT 'ONLINE/OFFLINE（离线走 RuleBasedLlmGatewayï¼‰',
  `status` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'PENDING' COMMENT 'PENDING/PLANNING/EXECUTING/CRITIQUING/REPLANNING/REPORTING/COMPLETED/FAILED/CANCELLED',
  `plan_json` text COLLATE utf8mb4_unicode_ci COMMENT '当前轮次的计划 DAG',
  `conclusion_json` text COLLATE utf8mb4_unicode_ci COMMENT '综合结论（含一致性标记与置信度）',
  `confidence` decimal(5,4) DEFAULT NULL COMMENT '综合置信度',
  `round_count` int NOT NULL DEFAULT '0',
  `max_rounds` int NOT NULL DEFAULT '3',
  `error_msg` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `started_at` datetime DEFAULT NULL,
  `completed_at` datetime DEFAULT NULL,
  `deleted` tinyint NOT NULL DEFAULT '0' COMMENT '逻辑删除：0未删除 1已删除',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_session_no` (`session_no`),
  KEY `idx_user_status` (`user_id`,`status`),
  KEY `idx_created` (`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能体会话';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `agent_step` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `session_id` bigint NOT NULL,
  `round_no` int NOT NULL DEFAULT '1' COMMENT '第几轮迭代',
  `seq_no` int NOT NULL COMMENT '轮内序号（时间线排序用）',
  `agent_name` varchar(40) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'Planner/Critic/Reporter/Executor/Evidence',
  `step_type` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'THOUGHT/ACTION/OBSERVATION/VERDICT',
  `thought` varchar(1000) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT 'LLM 推理摘要',
  `action` varchar(60) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '工具名',
  `action_input` text COLLATE utf8mb4_unicode_ci COMMENT '工具入参 JSON',
  `observation` text COLLATE utf8mb4_unicode_ci COMMENT '工具输出摘要',
  `status` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'SUCCESS/FAILED/TIMEOUT/SKIPPED',
  `latency_ms` int DEFAULT NULL,
  `token_usage` int NOT NULL DEFAULT '0',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_session_round_seq` (`session_id`,`round_no`,`seq_no`),
  KEY `idx_session_round_seq` (`session_id`,`round_no`,`seq_no`),
  CONSTRAINT `fk_astep_session` FOREIGN KEY (`session_id`) REFERENCES `agent_session` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能体执行步骤（时间线）';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `agent_report` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `session_id` bigint NOT NULL,
  `report_no` varchar(64) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT '智能体报告编号 AR+yyMMddHHmmss+随机',
  `format` varchar(10) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'MARKDOWN' COMMENT 'MARKDOWN/JSON/PDF',
  `summary` text COLLATE utf8mb4_unicode_ci COMMENT '一句话结论',
  `content` mediumtext COLLATE utf8mb4_unicode_ci COMMENT '报告正文',
  `evidence_json` text COLLATE utf8mb4_unicode_ci COMMENT '结论→step_id 溯源映射',
  `confidence` decimal(5,4) DEFAULT NULL,
  `deleted` tinyint NOT NULL DEFAULT '0' COMMENT '逻辑删除：0未删除 1已删除',
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_report_no` (`report_no`),
  KEY `idx_session` (`session_id`),
  CONSTRAINT `fk_arpt_session` FOREIGN KEY (`session_id`) REFERENCES `agent_session` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='智能体报告';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `tool_invocation_log` (
  `id` bigint NOT NULL AUTO_INCREMENT,
  `session_id` bigint NOT NULL,
  `step_id` bigint DEFAULT NULL,
  `tool_name` varchar(60) COLLATE utf8mb4_unicode_ci NOT NULL,
  `input_digest` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '入参摘要（脱敏，不落完整序列/SMILES 大文本）',
  `output_digest` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT '出参摘要',
  `status` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL COMMENT 'SUCCESS/FAILED/TIMEOUT',
  `latency_ms` int DEFAULT NULL,
  `error_msg` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `created_at` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_session_tool` (`session_id`,`tool_name`),
  KEY `idx_step` (`step_id`),
  CONSTRAINT `fk_til_session` FOREIGN KEY (`session_id`) REFERENCES `agent_session` (`id`),
  CONSTRAINT `fk_til_step` FOREIGN KEY (`step_id`) REFERENCES `agent_step` (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT='工具调用审计日志';
/*!40101 SET character_set_client = @saved_cs_client */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;


SET FOREIGN_KEY_CHECKS = 1;

-- -----------------------------------------------------------------------------
-- 3. 复制数据（非破坏性：synpharm 侧的原表与原数据一并保留）
--    实际行数：ddi_supported_drug 1323 / predict_task 3 / predict_result 2，其余为 0。
--    逐表显式列出列名，不依赖 `SELECT *` 的列序假设。
-- -----------------------------------------------------------------------------
USE synpharm_predict;

INSERT INTO synpharm_predict.`predict_task` (`id`, `task_no`, `user_id`, `predict_type`, `input_type`, `input_value`, `file_url`, `status`, `progress`, `error_message`, `ai_task_id`, `created_at`, `started_at`, `completed_at`, `deleted`)
  SELECT `id`, `task_no`, `user_id`, `predict_type`, `input_type`, `input_value`, `file_url`, `status`, `progress`, `error_message`, `ai_task_id`, `created_at`, `started_at`, `completed_at`, `deleted` FROM synpharm.`predict_task`;
INSERT INTO synpharm_predict.`predict_result` (`id`, `result_no`, `task_id`, `user_id`, `target_id`, `target_name`, `ligand_smiles`, `binding_affinity`, `confidence_score`, `confidence_level`, `prediction_data`, `interactions`, `dataset_source`, `created_at`, `deleted`)
  SELECT `id`, `result_no`, `task_id`, `user_id`, `target_id`, `target_name`, `ligand_smiles`, `binding_affinity`, `confidence_score`, `confidence_level`, `prediction_data`, `interactions`, `dataset_source`, `created_at`, `deleted` FROM synpharm.`predict_result`;
INSERT INTO synpharm_predict.`user_favorite` (`id`, `user_id`, `result_id`, `note`, `created_at`, `deleted`)
  SELECT `id`, `user_id`, `result_id`, `note`, `created_at`, `deleted` FROM synpharm.`user_favorite`;
INSERT INTO synpharm_predict.`batch_task` (`id`, `batch_id`, `user_id`, `file_path`, `total_count`, `success_count`, `fail_count`, `progress`, `status`, `algo_type`, `result_url`, `error_msg`, `create_time`, `update_time`, `deleted`)
  SELECT `id`, `batch_id`, `user_id`, `file_path`, `total_count`, `success_count`, `fail_count`, `progress`, `status`, `algo_type`, `result_url`, `error_msg`, `create_time`, `update_time`, `deleted` FROM synpharm.`batch_task`;
INSERT INTO synpharm_predict.`batch_task_item` (`id`, `batch_id`, `row_number`, `input_value`, `status`, `result_id`, `error_code`, `error_message`, `created_at`, `updated_at`, `deleted`)
  SELECT `id`, `batch_id`, `row_number`, `input_value`, `status`, `result_id`, `error_code`, `error_message`, `created_at`, `updated_at`, `deleted` FROM synpharm.`batch_task_item`;
INSERT INTO synpharm_predict.`ddi_supported_drug` (`id`, `drugbank_id`, `drug_name`, `smiles`, `smiles_hash`, `created_at`)
  SELECT `id`, `drugbank_id`, `drug_name`, `smiles`, `smiles_hash`, `created_at` FROM synpharm.`ddi_supported_drug`;
INSERT INTO synpharm_predict.`agent_session` (`id`, `session_no`, `user_id`, `goal`, `input_json`, `run_mode`, `status`, `plan_json`, `conclusion_json`, `confidence`, `round_count`, `max_rounds`, `error_msg`, `started_at`, `completed_at`, `deleted`, `created_at`, `updated_at`)
  SELECT `id`, `session_no`, `user_id`, `goal`, `input_json`, `run_mode`, `status`, `plan_json`, `conclusion_json`, `confidence`, `round_count`, `max_rounds`, `error_msg`, `started_at`, `completed_at`, `deleted`, `created_at`, `updated_at` FROM synpharm.`agent_session`;
INSERT INTO synpharm_predict.`agent_step` (`id`, `session_id`, `round_no`, `seq_no`, `agent_name`, `step_type`, `thought`, `action`, `action_input`, `observation`, `status`, `latency_ms`, `token_usage`, `created_at`)
  SELECT `id`, `session_id`, `round_no`, `seq_no`, `agent_name`, `step_type`, `thought`, `action`, `action_input`, `observation`, `status`, `latency_ms`, `token_usage`, `created_at` FROM synpharm.`agent_step`;
INSERT INTO synpharm_predict.`agent_report` (`id`, `session_id`, `report_no`, `format`, `summary`, `content`, `evidence_json`, `confidence`, `deleted`, `created_at`, `updated_at`)
  SELECT `id`, `session_id`, `report_no`, `format`, `summary`, `content`, `evidence_json`, `confidence`, `deleted`, `created_at`, `updated_at` FROM synpharm.`agent_report`;
INSERT INTO synpharm_predict.`tool_invocation_log` (`id`, `session_id`, `step_id`, `tool_name`, `input_digest`, `output_digest`, `status`, `latency_ms`, `error_msg`, `created_at`)
  SELECT `id`, `session_id`, `step_id`, `tool_name`, `input_digest`, `output_digest`, `status`, `latency_ms`, `error_msg`, `created_at` FROM synpharm.`tool_invocation_log`;

-- -----------------------------------------------------------------------------
-- 4. 核验清单（括号内为期望值）
-- -----------------------------------------------------------------------------
-- SELECT COUNT(*) FROM information_schema.tables
--   WHERE table_schema='synpharm_predict';                              -- 10
-- SELECT COUNT(*) FROM synpharm_predict.ddi_supported_drug;             -- 1323
-- SELECT COUNT(*) FROM synpharm_predict.predict_task;                   -- 3
-- SELECT COUNT(*) FROM synpharm_predict.predict_result;                 -- 2
-- SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE
--   WHERE TABLE_SCHEMA='synpharm_predict' AND REFERENCED_TABLE_NAME IS NOT NULL;  -- 8
-- SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE
--   WHERE TABLE_SCHEMA='synpharm_predict' AND REFERENCED_TABLE_SCHEMA<>'synpharm_predict'
--   AND REFERENCED_TABLE_NAME IS NOT NULL;                              -- 0（无跨 schema 外键）
