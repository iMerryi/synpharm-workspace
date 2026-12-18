package com.synpharm.design.domain.model;

import com.baomidou.mybatisplus.annotation.IdType;
import com.baomidou.mybatisplus.annotation.TableId;
import com.baomidou.mybatisplus.annotation.TableLogic;
import com.baomidou.mybatisplus.annotation.TableName;
import java.time.LocalDateTime;
import lombok.Data;

/**
 * metric_prediction_source · 评估指标 ← 预测域结论 的取数口径。
 *
 * <p>把「哪个指标取预测域哪个算法的哪个字段」放进表里而不是写死在代码里：
 * 换口径只改一行数据，答辩时能指着表说清每个数字从哪来；
 * 某个预测源不可用时禁用一行即可，不需要改代码重新发版。
 *
 * @author SynPharm Team
 */
@Data
@TableName("metric_prediction_source")
public class MetricPredictionSource {

    @TableId(value = "id", type = IdType.AUTO)
    private Long id;

    /** metric_definition.metric_code，如 DTI_CONFIDENCE */
    private String metricCode;

    /** DTI / PPI / DDI */
    private String algoType;

    /** CONFIDENCE_SCORE / BINDING_AFFINITY */
    private String valueField;

    /** REAL 实算 / SIMULATED 模拟 */
    private String realness;

    /** 写进快照的来源口径说明 */
    private String note;

    private Integer enabled;

    @TableLogic
    private Integer deleted;

    private LocalDateTime createdAt;

    private LocalDateTime updatedAt;
}
