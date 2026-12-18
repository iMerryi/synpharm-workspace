package com.synpharm.design.support.evaluation;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.synpharm.api.predict.PredictResultApi;
import com.synpharm.api.predict.PredictResultApi.PredictionLookup;
import com.synpharm.api.predict.PredictionSnapshot;
import com.synpharm.design.domain.model.CandidateMolecule;
import com.synpharm.design.domain.model.CandidatePrediction;
import com.synpharm.design.domain.model.MetricPredictionSource;
import com.synpharm.design.infrastructure.persistence.CandidatePredictionMapper;
import com.synpharm.design.infrastructure.persistence.MetricPredictionSourceMapper;
import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;

/**
 * 把预测域的结论回填成评估指标值（评级跨域打通）。
 *
 * <p>只在<b>评估冻结</b>时调用一次：生成流水线是毫秒级的，若每个候选都去跨服务取数，
 * 整条漏斗会从毫秒变分钟。取数的「口径」不写在这里，而在 {@code metric_prediction_source} 表里。
 *
 * <p><b>三条不越线的规矩</b>：
 * <ol>
 *   <li>取不到就不填：绝不拿 0 或历史值顶替，交给 {@code missingMetrics} 如实记账；</li>
 *   <li>每条回填都带来源与 realness（REAL / SIMULATED），写进 {@code scores[].note}；</li>
 *   <li>预测域不可用只是「本次取不到」，不让评估失败 —— 但也不假装「没算过」，
 *       缺失说明里会写明是「预测域不可用」还是「确实没有该分子的结论」。</li>
 * </ol>
 *
 * @author SynPharm Team
 */
@Slf4j
@Component
@RequiredArgsConstructor
public class PredictionMetricResolver {

    /** 与 metric_prediction_source.value_field 的取值一致 */
    private static final String FIELD_CONFIDENCE = "CONFIDENCE_SCORE";
    private static final String FIELD_AFFINITY = "BINDING_AFFINITY";

    private final MetricPredictionSourceMapper sourceMapper;
    private final CandidatePredictionMapper predictionMapper;
    private final PredictResultApi predictResultApi;

    /**
     * 按冻结基线的指标清单回填预测类指标。
     *
     * @param candidate 待评估候选
     * @param userId    候选归属用户；跨域取数必须带上，避免读到别人的预测
     * @param context   冻结基线装配出的评估上下文（只回填它真正配置了的指标）
     */
    public Projection resolve(CandidateMolecule candidate, Long userId, EvaluationDtos.EvalContext context) {
        Map<String, BigDecimal> values = new LinkedHashMap<>();
        Map<String, String> providedNotes = new LinkedHashMap<>();
        Map<String, String> missingNotes = new LinkedHashMap<>();
        Map<String, Object> stats = new LinkedHashMap<>();

        Set<String> configured = new LinkedHashSet<>();
        for (EvaluationDtos.ScoredMetric metric : context.metrics()) {
            if (metric.code() != null) {
                configured.add(metric.code());
            }
        }
        List<MetricPredictionSource> sources = applicableSources(configured);
        if (sources.isEmpty()) {
            // 没配任何预测类指标（或表还没建）：保持「只有理化指标」的原行为
            return new Projection(values, providedNotes, missingNotes, stats);
        }

        List<CandidatePrediction> attached = predictionMapper.selectList(
                Wrappers.lambdaQuery(CandidatePrediction.class)
                        .eq(CandidatePrediction::getCandidateId, candidate.getId())
                        .orderByDesc(CandidatePrediction::getId));

        List<PredictionSnapshot> pulled = List.of();
        boolean lookupAttempted = false;
        boolean lookupAvailable = true;

        for (MetricPredictionSource source : sources) {
            Hit hit = fromAttached(attached, source);
            if (hit == null && !lookupAttempted) {
                // 一次请求取全部算法的最近结论，避免每个指标各调一次
                lookupAttempted = true;
                String smiles = ligandSmiles(candidate);
                if (StringUtils.hasText(smiles) && userId != null) {
                    PredictionLookup lookup = predictResultApi.latestOrUnavailable(userId, smiles);
                    lookupAvailable = lookup.available();
                    pulled = lookup.snapshots();
                }
            }
            if (hit == null) {
                hit = fromPredict(pulled, source);
            }

            if (hit == null) {
                missingNotes.put(source.getMetricCode(), missingHint(source, lookupAttempted, lookupAvailable));
                continue;
            }
            values.put(source.getMetricCode(), hit.value());
            providedNotes.put(source.getMetricCode(), hit.note());
        }

        if (lookupAttempted) {
            stats.put("prediction_lookup", lookupAvailable ? "predict-internal" : "unavailable");
            stats.put("prediction_rows", pulled.size());
        } else {
            stats.put("prediction_lookup", "attached-only");
        }
        stats.put("prediction_metrics_requested", sources.size());
        stats.put("prediction_metrics_returned", values.size());
        List<String> provenance = new ArrayList<>(values.size());
        values.forEach((code, value) -> provenance.add(code + " ← "
                + providedNotes.getOrDefault(code, "") + " = " + value));
        if (!provenance.isEmpty()) {
            stats.put("prediction_sources", provenance);
        }
        return new Projection(values, providedNotes, missingNotes, stats);
    }

    // ------------------------------------------------------------------ 取数

    private List<MetricPredictionSource> applicableSources(Set<String> configured) {
        if (configured.isEmpty()) {
            return List.of();
        }
        List<MetricPredictionSource> enabled = sourceMapper.selectList(
                Wrappers.lambdaQuery(MetricPredictionSource.class)
                        .eq(MetricPredictionSource::getEnabled, 1)
                        .orderByAsc(MetricPredictionSource::getId));
        List<MetricPredictionSource> out = new ArrayList<>();
        for (MetricPredictionSource source : enabled) {
            if (source.getMetricCode() != null && configured.contains(source.getMetricCode())) {
                out.add(source);
            }
        }
        return out;
    }

    /** 用户在本页「回写」过的结论优先：那是他明确认可过的证据 */
    private Hit fromAttached(List<CandidatePrediction> rows, MetricPredictionSource source) {
        for (CandidatePrediction row : rows) {
            if (!source.getAlgoType().equalsIgnoreCase(row.getAlgoType())) {
                continue;
            }
            BigDecimal value = pick(row.getConfidenceScore(), row.getBindingAffinity(), source.getValueField());
            if (value == null) {
                continue;
            }
            return new Hit(value, noteOf(source, "回写", row.getId(),
                    firstText(row.getTargetName(), row.getTargetId())));
        }
        return null;
    }

    private Hit fromPredict(List<PredictionSnapshot> rows, MetricPredictionSource source) {
        for (PredictionSnapshot row : rows) {
            if (!source.getAlgoType().equalsIgnoreCase(row.getAlgoType())) {
                continue;
            }
            BigDecimal value = pick(row.getConfidenceScore(), row.getBindingAffinity(), source.getValueField());
            if (value == null) {
                continue;
            }
            return new Hit(value, noteOf(source, "预测", row.getId(),
                    firstText(row.getTargetName(), row.getTargetId())));
        }
        return null;
    }

    private BigDecimal pick(BigDecimal confidence, BigDecimal affinity, String valueField) {
        if (FIELD_CONFIDENCE.equalsIgnoreCase(valueField)) {
            return confidence;
        }
        if (FIELD_AFFINITY.equalsIgnoreCase(valueField)) {
            return affinity;
        }
        log.warn("metric_prediction_source 配置了未知 value_field：{}，该行被忽略", valueField);
        return null;
    }

    // ------------------------------------------------------------------ 文案

    private String noteOf(MetricPredictionSource source, String origin, Long id, String target) {
        String realness = source.getRealness() == null ? "REAL" : source.getRealness();
        String where = target == null ? "" : "靶点 " + target + "；";
        return "预测域回填：" + source.getAlgoType() + " " + origin + " #" + id
                + "（" + where + realness + "）";
    }

    private String missingHint(MetricPredictionSource source, boolean lookupAttempted, boolean lookupAvailable) {
        if (lookupAttempted && !lookupAvailable) {
            return "预测域暂不可用，本次未能回填" + source.getAlgoType() + "结论（不是算出来为 0）";
        }
        return "预测域没有该分子的" + source.getAlgoType() + "结论：未运行预测，或其输入 SMILES 与候选不一致";
    }

    private String ligandSmiles(CandidateMolecule candidate) {
        return StringUtils.hasText(candidate.getCanonicalSmiles())
                ? candidate.getCanonicalSmiles() : candidate.getSmiles();
    }

    private static String firstText(String a, String b) {
        if (StringUtils.hasText(a)) {
            return a;
        }
        return StringUtils.hasText(b) ? b : null;
    }

    private record Hit(BigDecimal value, String note) {
    }

    /**
     * 回填结果。
     *
     * @param values        指标码 → 值（只含真正取到的）
     * @param providedNotes 指标码 → 来源说明（写进 scores[].note）
     * @param missingNotes  指标码 → 缺失原因（取不到时用，替代「计算层未返回」这类误导文案）
     * @param stats         写进 engineVersions 的取数痕迹（哪个源、几条）
     */
    public record Projection(Map<String, BigDecimal> values,
                             Map<String, String> providedNotes,
                             Map<String, String> missingNotes,
                             Map<String, Object> stats) {
    }
}
