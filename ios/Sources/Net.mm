#import "Net.h"
#include <onnxruntime/onnxruntime_cxx_api.h>
#include <memory>
#include <vector>
#include <string>

static NSError *fault(const char *what) { return [NSError errorWithDomain:@"Net" code:1 userInfo:@{NSLocalizedDescriptionKey: @(what)}]; }
static Ort::Env &env() { static Ort::Env e(ORT_LOGGING_LEVEL_ERROR, "manga"); return e; }

@implementation Net { std::unique_ptr<Ort::Session> _net; }
- (nullable instancetype)initWithPath:(NSString *)path threads:(int)threads error:(NSError **)error {
    if (!(self = [super init])) return nil;
    try {
        Ort::SessionOptions o; o.SetIntraOpNumThreads(threads); o.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_ALL);
        o.AddConfigEntry("session.intra_op.allow_spinning", "0");          // no busy waiting: less heat
        _net = std::make_unique<Ort::Session>(env(), path.fileSystemRepresentation, o);
    } catch (const std::exception &e) { if (error) *error = fault(e.what()); return nil; }
    return self;
}
- (nullable NSArray<NSData *> *)run:(NSString *)input data:(const float *)data shape:(NSArray<NSNumber *> *)shape
                              extra:(nullable NSString *)extra values:(nullable NSArray<NSNumber *> *)values
                            outputs:(NSArray<NSString *> *)outputs shapes:(NSMutableArray<NSArray<NSNumber *> *> *)shapes error:(NSError **)error {
    try {
        auto mem = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
        std::vector<int64_t> dims; size_t n = 1; for (NSNumber *d in shape) { dims.push_back(d.longLongValue); n *= d.longLongValue; }
        std::vector<int64_t> whole; std::vector<Ort::Value> in; std::vector<const char *> names{input.UTF8String};
        in.push_back(Ort::Value::CreateTensor<float>(mem, const_cast<float *>(data), n, dims.data(), dims.size()));
        if (extra) {
            for (NSNumber *v in values) whole.push_back(v.longLongValue);
            std::vector<int64_t> d{1, (int64_t)whole.size()}; names.push_back(extra.UTF8String);
            in.push_back(Ort::Value::CreateTensor<int64_t>(mem, whole.data(), whole.size(), d.data(), d.size()));
        }
        std::vector<const char *> wanted; for (NSString *o in outputs) wanted.push_back(o.UTF8String);
        auto got = _net->Run(Ort::RunOptions{nullptr}, names.data(), in.data(), in.size(), wanted.data(), wanted.size());
        NSMutableArray<NSData *> *out = [NSMutableArray array];
        for (auto &v : got) {
            auto info = v.GetTensorTypeAndShapeInfo(); size_t count = info.GetElementCount();
            NSMutableArray<NSNumber *> *s = [NSMutableArray array]; for (auto d : info.GetShape()) [s addObject:@(d)]; [shapes addObject:s];
            if (info.GetElementType() == ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64) {
                const int64_t *p = v.GetTensorData<int64_t>(); std::vector<float> f(p, p + count); [out addObject:[NSData dataWithBytes:f.data() length:count * 4]];
            } else if (info.GetElementType() == ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT) [out addObject:[NSData dataWithBytes:v.GetTensorData<float>() length:count * 4]];
            else { if (error) *error = fault("unexpected kind of output"); return nil; }
        }
        return out;
    } catch (const std::exception &e) { if (error) *error = fault(e.what()); return nil; }
}
@end
