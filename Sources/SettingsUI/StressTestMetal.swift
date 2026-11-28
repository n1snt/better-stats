import Metal

enum StressTestMetal {
    // One small command in flight: stopping never leaves a queue of GPU work.
    static func run(_ budget: StressTestBudget) -> String? {
        guard budget.canContinue else { return nil }
        guard let device = MTLCreateSystemDefaultDevice() else { return "No Metal GPU is available." }
        let count = 65_536
        guard let queue = device.makeCommandQueue(),
              let output = device.makeBuffer(length: count * MemoryLayout<Float>.stride, options: .storageModePrivate)
        else { return "Metal couldn’t allocate the test resources." }
        let pipeline: MTLComputePipelineState
        do {
            let library = try device.makeLibrary(source: """
                #include <metal_stdlib>
                using namespace metal;
                kernel void exercise(device float *out [[buffer(0)]], uint i [[thread_position_in_grid]]) {
                    float x = float(i);
                    for (uint j = 0; j < 64; ++j) x = sin(x) + cos(x);
                    out[i] = x;
                }
                """, options: nil)
            guard let function = library.makeFunction(name: "exercise") else { return "Metal couldn’t load the test kernel." }
            pipeline = try device.makeComputePipelineState(function: function)
        } catch { return "Metal couldn’t prepare the test: \(error.localizedDescription)" }

        let width = pipeline.threadExecutionWidth
        while budget.canContinue {
            let error: String? = autoreleasepool {
                guard let command = queue.makeCommandBuffer(), let encoder = command.makeComputeCommandEncoder()
                else { return "Metal couldn’t create a compute command." }
                encoder.setComputePipelineState(pipeline)
                encoder.setBuffer(output, offset: 0, index: 0)
                encoder.dispatchThreadgroups(.init(width: count / width, height: 1, depth: 1),
                                             threadsPerThreadgroup: .init(width: width, height: 1, depth: 1))
                encoder.endEncoding()
                guard budget.canContinue else { return nil }
                command.commit()
                command.waitUntilCompleted()
                return command.status == .completed ? nil : command.error?.localizedDescription ?? "Metal stopped the test."
            }
            if let error { return error }
        }
        return nil
    }
}
