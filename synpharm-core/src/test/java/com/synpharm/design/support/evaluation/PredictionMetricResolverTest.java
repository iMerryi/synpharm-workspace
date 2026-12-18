package com.synpharm.design.support.evaluation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

import com.synpharm.api.predict.PredictResultApi;
import com.synpharm.api.predict.PredictResultApi.PredictionLookup;
import com.synpharm.api.predict.PredictionSnapshot;
import com.synpharm.design.domain.model.CandidateMolecule;
import com.synpharm.design.domain.model.CandidatePrediction;
import com.synpharm.design.domain.model.MetricPredictionSource;
import com.synpharm.design.infrastructure.persistence.CandidatePredictionMapper;
import com.synpharm.design.infrastructure.persistence.MetricPredictionSourceMapper;
import java.math.BigDecimal;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.mockito.junit.jupiter.MockitoSettings;
import org.mockito.quality.Strictness;

/**
 * 预测域回填：口径来自表、取不到不填 0、来源写进 note。
 *
 * <p>锁住四条行为：
 * <ul>
 *   <li>用户在评估页「回写」过的结论优先于自动拉取；</li>
 *   <li>回写没有时，用预测域的最近结论兜底；</li>
 *   <li>预测域不可用 → 缺失说明写「不可用」，不能伪装成「没算过」；</li>
 *   <li>表里没配的指标、或基线没启用的指标，一律不拉取也不填。</li>
 * </ul>
 *
 * @author SynPharm Team
 */
@ExtendWith(MockitoExtension.class)
@MockitoSettings(strictness = Strictness.LENIENT)
class PredictionMetricResolverTest {

    @Mock
    private MetricPredictionSourceMapper sourceMapper;

    @Mock
    private CandidatePredictionMapper predictionMapper;

    @Mock
    private PredictResultApi predictResultApi;

    @InjectMocks
    private PredictionMetricResolver resolver;

    private static EvaluationDtos.EvalContext ctxWith(String... codes) {
        List<EvaluationDtos.ScoredMetric> metrics = java.util.Arrays.stream(codes)
                .map(code -> new EvaluationDtos.ScoredMetric(code, new BigDecimal("0.3"),
                        "HIGHER", BigDecimal.ZERO, BigDecimal.ONE, null, null, null, null))
                .toList();
        return new EvaluationDtos.EvalContext(1L, 2L, metrics, List.of(), List.of());
    }

    private static MetricPredictionSource source(String code, String algo, String field) {
        MetricPredictionSource s = new MetricPredictionSource();
        s.setId(1L);
        s.setMetricCode(code);
        s.setAlgoType(algo);
        s.setValueField(field);
        s.setRealness("REAL");
        s.setNote("来源口径");
        s.setEnabled(1);
        return s;
    }

    private static CandidateMolecule candidate() {
        CandidateMolecule c = new CandidateMolecule();
        c.setId(7L);
        c.setProjectId(3L);
        c.setSmiles("CCO");
        return c;
    }

    @Test
    @DisplayName("已回写的结论优先：用回写行的置信度，note 标 realness")
    void attachedPredictionWins() {
        when(sourceMapper.selectList(any()))
                .thenReturn(List.of(source("DTI_CONFIDENCE", "DTI", "CONFIDENCE_SCORE")));
        CandidatePrediction row = new CandidatePrediction();
        row.setId(55L);
        row.setAlgoType("DTI");
        row.setTargetName("EGFR");
        row.setConfidenceScore(new BigDecimal("0.8612"));
        when(predictionMapper.selectList(any())).thenReturn(List.of(row));

        PredictionMetricResolver.Projection p = resolver.resolve(candidate(), 42L, ctxWith("DTI_CONFIDENCE"));

        assertThat(p.values()).containsEntry("DTI_CONFIDENCE", new BigDecimal("0.8612"));
        assertThat(p.providedNotes().get("DTI_CONFIDENCE"))
                .contains("回写 #55").contains("EGFR").contains("REAL");
        assertThat(p.missingNotes()).isEmpty();
        // 回写命中就不该再去预测域拉一次
        assertThat(p.stats()).containsEntry("prediction_lookup", "attached-only");
    }

    @Test
    @DisplayName("没有回写时从预测域拉最近结论")
    void fallsBackToPredictDomain() {
        when(sourceMapper.selectList(any()))
                .thenReturn(List.of(source("DTI_CONFIDENCE", "DTI", "CONFIDENCE_SCORE")));
        when(predictionMapper.selectList(any())).thenReturn(List.of());
        when(predictResultApi.latestOrUnavailable(42L, "CCO")).thenReturn(PredictionLookup.available(
                List.of(PredictionSnapshot.builder()
                        .id(12L).algoType("DTI").targetName("EGFR")
                        .confidenceScore(new BigDecimal("0.9")).build())));

        PredictionMetricResolver.Projection p = resolver.resolve(candidate(), 42L, ctxWith("DTI_CONFIDENCE"));

        assertThat(p.values()).containsEntry("DTI_CONFIDENCE", new BigDecimal("0.9"));
        assertThat(p.providedNotes().get("DTI_CONFIDENCE")).contains("预测 #12");
        assertThat(p.stats()).containsEntry("prediction_lookup", "predict-internal");
    }

    @Test
    @DisplayName("预测域不可用 → 缺失说明写「不可用」，不填 0")
    void unavailableLookupMarksReason() {
        when(sourceMapper.selectList(any()))
                .thenReturn(List.of(source("DTI_CONFIDENCE", "DTI", "CONFIDENCE_SCORE")));
        when(predictionMapper.selectList(any())).thenReturn(List.of());
        when(predictResultApi.latestOrUnavailable(42L, "CCO")).thenReturn(PredictionLookup.unavailable());

        PredictionMetricResolver.Projection p = resolver.resolve(candidate(), 42L, ctxWith("DTI_CONFIDENCE"));

        assertThat(p.values()).isEmpty();
        assertThat(p.providedNotes()).isEmpty();
        assertThat(p.missingNotes().get("DTI_CONFIDENCE")).contains("不可用");
        assertThat(p.stats()).containsEntry("prediction_lookup", "unavailable");
    }

    @Test
    @DisplayName("基线没启用的指标即使表里有映射也不拉取")
    void onlyConfiguredMetrics() {
        when(sourceMapper.selectList(any()))
                .thenReturn(List.of(source("DTI_CONFIDENCE", "DTI", "CONFIDENCE_SCORE")));
        when(predictionMapper.selectList(any())).thenReturn(List.of());

        PredictionMetricResolver.Projection p = resolver.resolve(candidate(), 42L, ctxWith("QED"));

        assertThat(p.values()).isEmpty();
        assertThat(p.missingNotes()).isEmpty();
        assertThat(p.stats()).isEmpty();
    }
}
