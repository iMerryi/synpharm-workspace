package com.synpharm.design.infrastructure.persistence;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.synpharm.design.domain.model.MetricPredictionSource;
import org.apache.ibatis.annotations.Mapper;

/**
 * metric_prediction_source 数据访问接口。
 *
 * @author SynPharm Team
 */
@Mapper
public interface MetricPredictionSourceMapper extends BaseMapper<MetricPredictionSource> {
}
