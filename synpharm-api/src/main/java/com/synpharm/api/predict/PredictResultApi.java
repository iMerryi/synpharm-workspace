package com.synpharm.api.predict;

import com.synpharm.common.api.Result;
import com.synpharm.common.constant.ServiceNames;
import feign.FeignException;
import java.util.List;
import org.springframework.cloud.openfeign.FeignClient;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;

/**
 * 预测域（{@code synpharm-predict}）的服务间契约：按分子取最近一次结论。
 *
 * <p>端点走 {@code /internal/**}：网关不路由该前缀，调用方必须经服务发现直连，
 * 并由 {@code InternalTokenFeignInterceptor} 自动带上 {@code X-Internal-Token}。
 *
 * <p><b>为什么失败要区分「没有结论」和「预测域挂了」</b>：
 * 评估冻结只是<b>尽力</b>回填预测类指标——取不到就记进 {@code missingMetrics}，
 * 不该让一次评估因为下游抖动而失败；但「下游挂了」必须让调用方知道，
 * 否则用户会以为「预测域确实没算过这个分子」，进而反复重跑。
 *
 * @author SynPharm Team
 */
@FeignClient(name = ServiceNames.PREDICT, path = "/internal/predictions")
public interface PredictResultApi {

    /** 原始信封（保留给需要读 message / errorCode 的调用方） */
    @GetMapping("/latest")
    Result<List<PredictionSnapshot>> latestEnvelope(@RequestParam("userId") Long userId,
                                                    @RequestParam("smiles") String smiles);

    /**
     * 按用户 + 分子取最近结论。
     *
     * <p>下游不可达 / 非 2xx / 业务码非 0 一律返回 {@code available=false} 的空结果，
     * 由调用方决定是降级继续还是提示重试 —— 这里不抛异常，避免评估冻结被下游抖动带崩。
     */
    default PredictionLookup latestOrUnavailable(Long userId, String smiles) {
        Result<List<PredictionSnapshot>> envelope;
        try {
            envelope = latestEnvelope(userId, smiles);
        } catch (FeignException e) {
            return PredictionLookup.unavailable();
        }
        if (envelope == null
                || envelope.getCode() == null
                || envelope.getCode() != Result.SUCCESS_CODE) {
            return PredictionLookup.unavailable();
        }
        return PredictionLookup.available(envelope.getData() == null ? List.of() : envelope.getData());
    }

    /**
     * 查询结果。
     *
     * @param available {@code false} 表示「预测域不可用」，与「可用但没有这个分子的结论」
     *                  （{@code available=true, snapshots=[]}）是两件事
     */
    record PredictionLookup(boolean available, List<PredictionSnapshot> snapshots) {

        public static PredictionLookup unavailable() {
            return new PredictionLookup(false, List.of());
        }

        public static PredictionLookup available(List<PredictionSnapshot> snapshots) {
            return new PredictionLookup(true, snapshots);
        }
    }
}
