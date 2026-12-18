package com.synpharm.api.predict;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import lombok.AllArgsConstructor;
import lombok.Builder;
import lombok.Data;
import lombok.NoArgsConstructor;

/**
 * 预测域的一条结论快照 —— <b>跨服务契约</b>。
 *
 * <p>只带评估需要的字段，不复制预测域的完整明细：
 * <ul>
 *   <li>评估要的是「这个分子在这个靶点上算出了什么值」，
 *       明细（相互作用残基、完整 predictionData）留在预测域；</li>
 *   <li>字段越多，两边演化越容易错位。要更细的明细请回预测域按 {@code id} 取。</li>
 * </ul>
 *
 * @author SynPharm Team
 */
@Data
@Builder
@NoArgsConstructor
@AllArgsConstructor
public class PredictionSnapshot {

    /** predict_result.id，回查原始明细用 */
    private Long id;

    /** DTI / PPI / DDI */
    private String algoType;

    private String targetId;

    private String targetName;

    private String ligandSmiles;

    /** kcal/mol；DTI 分类模型当前无回归值，可能为空 */
    private BigDecimal bindingAffinity;

    /** 0~1 */
    private BigDecimal confidenceScore;

    /** high / medium / low */
    private String confidenceLevel;

    private LocalDateTime createdAt;
}
