package com.synpharm.predict.application.impl;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.synpharm.api.predict.PredictionSnapshot;
import com.synpharm.common.exception.BizException;
import com.synpharm.predict.domain.model.PredictResult;
import com.synpharm.predict.infrastructure.persistence.PredictResultMapper;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

/**
 * 内部取数：同一算法只给最新一条，解析不出来的旧数据宁可跳过。
 *
 * @author SynPharm Team
 */
@ExtendWith(MockitoExtension.class)
class PredictionLookupServiceImplTest {

    @Mock
    private PredictResultMapper resultMapper;

    /** 真实 ObjectMapper 参与解析，避免把 JSON 字段约定测成假的 */
    private final ObjectMapper objectMapper = new ObjectMapper();

    private PredictionLookupServiceImpl service;

    @BeforeEach
    void setUp() {
        service = new PredictionLookupServiceImpl(resultMapper, objectMapper);
    }

    private static PredictResult row(Long id, String algoType, double confidence, String targetName) {
        PredictResult r = new PredictResult();
        r.setId(id);
        r.setUserId(9L);
        r.setLigandSmiles("CCO");
        r.setTargetName(targetName);
        r.setConfidenceScore(confidence);
        r.setPredictionData("{\"algoType\":\"" + algoType + "\"}");
        return r;
    }

    @Test
    @DisplayName("同一算法多条时只回最新一条（按 id 倒序取首个）")
    void keepsLatestPerAlgo() {
        when(resultMapper.selectList(any())).thenReturn(List.of(
                row(20L, "DTI", 0.91, "EGFR"),
                row(19L, "DTI", 0.42, "EGFR"),
                row(18L, "DDI", 0.13, "CYP3A4")));

        List<PredictionSnapshot> rows = service.latestByLigand(9L, "CCO", null);

        assertThat(rows).hasSize(2);
        assertThat(rows.get(0).getAlgoType()).isEqualTo("DTI");
        assertThat(rows.get(0).getConfidenceScore()).isEqualByComparingTo("0.91");
        assertThat(rows.get(1).getAlgoType()).isEqualTo("DDI");
    }

    @Test
    @DisplayName("predictionData 里没有 algoType 的旧数据直接跳过，不能猜")
    void skipsRowsWithoutAlgoType() {
        PredictResult legacy = row(30L, "DTI", 0.5, "EGFR");
        legacy.setPredictionData("{\"protein\":\"x\"}");
        PredictResult broken = row(31L, "DTI", 0.5, "EGFR");
        broken.setPredictionData("not-json");
        when(resultMapper.selectList(any())).thenReturn(List.of(legacy, broken));

        assertThat(service.latestByLigand(9L, "CCO", null)).isEmpty();
    }

    @Test
    @DisplayName("指定 algoType 时只返回该类结论")
    void filtersByAlgoType() {
        when(resultMapper.selectList(any())).thenReturn(List.of(
                row(20L, "DTI", 0.91, "EGFR"),
                row(18L, "DDI", 0.13, "CYP3A4")));

        List<PredictionSnapshot> rows = service.latestByLigand(9L, "CCO", "ddi");

        assertThat(rows).hasSize(1);
        assertThat(rows.get(0).getAlgoType()).isEqualTo("DDI");
    }

    @Test
    @DisplayName("没有命中返回空列表而不是报错")
    void emptyWhenNothingMatched() {
        when(resultMapper.selectList(any())).thenReturn(List.of());
        assertThat(service.latestByLigand(9L, "CCO", null)).isEmpty();
    }

    @Test
    @DisplayName("userId / smiles 缺失 = 调用方写错了，必须 400")
    void rejectsMissingIdentity() {
        assertThatThrownBy(() -> service.latestByLigand(null, "CCO", null)).isInstanceOf(BizException.class);
        assertThatThrownBy(() -> service.latestByLigand(9L, "  ", null)).isInstanceOf(BizException.class);
    }
}
