package com.synpharm.predict.application.impl;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.synpharm.api.predict.PredictionSnapshot;
import com.synpharm.common.error.ErrorCode;
import com.synpharm.common.exception.BizException;
import com.synpharm.predict.application.PredictionLookupService;
import com.synpharm.predict.domain.model.PredictResult;
import com.synpharm.predict.infrastructure.persistence.PredictResultMapper;
import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

/**
 * 按「用户 + 分子」取最近预测结论。
 *
 * <p>两个刻意的取舍：
 * <ol>
 *   <li><b>SMILES 精确匹配，不做结构归一</b>：预测域落库的是用户当时的原始输入，
 *       归一化后再比会把「同一结构不同写法」判成同一分子，等于替用户改输入。
 *       匹配不上就返回空，让上游如实记成「没算过」。</li>
 *   <li><b>algoType 从 prediction_data 里读</b>：predict_result 没有单独的算法列，
 *       解析失败的旧数据一律跳过 —— 宁可少一条，也不能把 DDI 的置信度当成 DTI 的。</li>
 * </ol>
 *
 * @author SynPharm Team
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class PredictionLookupServiceImpl implements PredictionLookupService {

    /** 同一分子的历史结论不会很多，限制一次扫描量，避免老用户把接口拖慢 */
    private static final int SCAN_LIMIT = 50;

    private final PredictResultMapper resultMapper;
    private final ObjectMapper objectMapper;

    @Override
    public List<PredictionSnapshot> latestByLigand(Long userId, String smiles, String algoType) {
        if (userId == null) {
            throw new BizException(ErrorCode.VALIDATION_FAILED,
                    "内部取数必须指定 userId：跨域读取不能把别人的预测当成自己的证据");
        }
        if (!StringUtils.hasText(smiles)) {
            throw new BizException(ErrorCode.VALIDATION_FAILED, "smiles 不能为空");
        }
        String wanted = algoType == null ? null : algoType.trim().toUpperCase();

        List<PredictResult> rows = resultMapper.selectList(
                new LambdaQueryWrapper<PredictResult>()
                        .eq(PredictResult::getUserId, userId)
                        .eq(PredictResult::getLigandSmiles, smiles.trim())
                        .orderByDesc(PredictResult::getId)
                        .last("LIMIT " + SCAN_LIMIT));

        Map<String, PredictionSnapshot> latestByAlgo = new LinkedHashMap<>();
        for (PredictResult row : rows) {
            String type = algoTypeOf(row);
            if (type == null) {
                continue;
            }
            if (wanted != null && !wanted.equals(type)) {
                continue;
            }
            // rows 已按 id 倒序，第一次见到的就是该算法最新一条
            latestByAlgo.putIfAbsent(type, toSnapshot(row, type));
        }
        return new ArrayList<>(latestByAlgo.values());
    }

    private String algoTypeOf(PredictResult row) {
        if (!StringUtils.hasText(row.getPredictionData())) {
            return null;
        }
        try {
            JsonNode node = objectMapper.readTree(row.getPredictionData());
            JsonNode type = node == null ? null : node.get("algoType");
            if (type == null || type.isNull() || !StringUtils.hasText(type.asText())) {
                return null;
            }
            return type.asText().trim().toUpperCase();
        } catch (Exception e) {
            log.warn("预测结果 {} 的 predictionData 解析失败，跳过：{}", row.getId(), e.getMessage());
            return null;
        }
    }

    private PredictionSnapshot toSnapshot(PredictResult row, String algoType) {
        return PredictionSnapshot.builder()
                .id(row.getId())
                .algoType(algoType)
                .targetId(row.getTargetId())
                .targetName(row.getTargetName())
                .ligandSmiles(row.getLigandSmiles())
                .bindingAffinity(row.getBindingAffinity() == null ? null : BigDecimal.valueOf(row.getBindingAffinity()))
                .confidenceScore(row.getConfidenceScore() == null ? null : BigDecimal.valueOf(row.getConfidenceScore()))
                .confidenceLevel(row.getConfidenceLevel())
                .createdAt(row.getCreatedAt())
                .build();
    }
}
