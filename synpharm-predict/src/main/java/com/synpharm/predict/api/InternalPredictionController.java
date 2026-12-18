package com.synpharm.predict.api;

import com.synpharm.api.predict.PredictionSnapshot;
import com.synpharm.common.api.Result;
import com.synpharm.predict.application.PredictionLookupService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * 预测域 · 服务间取数端点（{@code /internal/**}，网关不路由）。
 *
 * <p>存在的唯一理由：设计域评估冻结要回填 {@code DTI_CONFIDENCE} / {@code DDI_PROBABILITY}
 * 这类「语义本来就属于预测域」的指标。让 core 直连 {@code synpharm_predict} 库会破坏
 * 「一库一写入方」的拆分铁律（R2），所以只暴露这一条读接口。
 *
 * <p>身份由 {@code InternalRequestFilter} 守门（{@code X-Internal-Token}，fail-closed）；
 * 用户维度不靠头传递，而是显式 {@code userId} 参数 —— 内部令牌证明「是自己人」，
 * 不能证明「读谁的数据」。
 *
 * @author SynPharm Team
 */
@RestController
@RequestMapping("/internal/predictions")
@RequiredArgsConstructor
@Tag(name = "预测域 · 内部取数", description = "仅供服务间调用：按用户 + 分子取最近结论")
public class InternalPredictionController {

    private final PredictionLookupService predictionLookupService;

    @GetMapping("/latest")
    @Operation(summary = "按用户 + 分子取最近结论",
            description = "同一算法只返回最新一条；没有命中返回空数组（不是错误）")
    public Result<List<PredictionSnapshot>> latest(
            @RequestParam("userId") Long userId,
            @RequestParam("smiles") String smiles,
            @RequestParam(value = "algoType", required = false) String algoType) {
        return Result.success(predictionLookupService.latestByLigand(userId, smiles, algoType));
    }
}
