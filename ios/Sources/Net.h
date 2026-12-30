#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// One model file, run by ONNX Runtime on the processor. A thin wrapper, because Swift can't call the C++ library itself.
@interface Net : NSObject
- (nullable instancetype)initWithPath:(NSString *)path threads:(int)threads error:(NSError **)error;
/// Puts one block of floats in (and, if named, a second one of whole numbers) and gives back the named outputs, always as floats.
- (nullable NSArray<NSData *> *)run:(NSString *)input data:(const float *)data shape:(NSArray<NSNumber *> *)shape
                              extra:(nullable NSString *)extra values:(nullable NSArray<NSNumber *> *)values
                            outputs:(NSArray<NSString *> *)outputs shapes:(NSMutableArray<NSArray<NSNumber *> *> *)shapes
                              error:(NSError **)error NS_SWIFT_NAME(run(_:data:shape:extra:values:outputs:shapes:));
@end
NS_ASSUME_NONNULL_END
