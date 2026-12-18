package com.synpharm.predict.application;

import com.synpharm.api.predict.PredictionSnapshot;
import java.util.List;

/**
 * 内部取数：按「用户 + 分子」查最近一次预测结论。
 *
 * <p>只给服务间调用（设计域评估冻结回填预测类指标），不面向用户：
 * 用户可见的历史/结果查询走 {@link ResultService}，那一条有分页与归属语义。
 *
 * @author SynPharm Team
 */
public interface PredictionLookupService {

    /**
     * 最近一次结论，按算法去重（同一算法只返回最新一条）。
     *
     * @param userId   结论归属用户，不允许为空 —— 跨域读取不能把别人的预测当自己的证据
     * @param smiles   配体 SMILES，按预测域落库的原始输入精确匹配
     * @param algoType 可选，DTI/PPI/DDI；为空则全部算法各取最新一条
     * @return 命中的结论；没有命中返回空列表（不是错误）
     */
    List<PredictionSnapshot> latestByLigand(Long userId, String smiles, String algoType);
}
