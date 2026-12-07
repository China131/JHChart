#import "JHChart.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString *const JHMapChartErrorDomain;

typedef NS_ENUM(NSInteger, JHMapChartError) {
    JHMapChartErrorInvalidGeoJSON = 1,
    JHMapChartErrorInvalidIdentifier,
    JHMapChartErrorInvalidGeometry
};

typedef NS_ENUM(NSInteger, JHMapChartProjection) {
    JHMapChartProjectionMercator,
    JHMapChartProjectionEquirectangular
};

@interface JHMapRegion : NSObject

@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, copy, readonly) NSString *title;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// 读取 WGS84 的 Polygon 和 MultiPolygon FeatureCollection。nil 表示使用 feature.id。
/// 区域标识必须唯一。跨越反子午线的多边形应在 GeoJSON 中拆分。
+ (nullable NSArray<JHMapRegion *> *)regionsFromGeoJSONData:(NSData *)data
                                        identifierProperty:(nullable NSString *)identifierProperty
                                                     error:(NSError **)error;

@end

@class JHMapChart;

@protocol JHMapChartDelegate <NSObject>
@optional
- (void)mapChart:(JHMapChart *)chart didSelectRegion:(JHMapRegion *)region;
@end

@interface JHMapChart : JHChart

@property (nonatomic, copy, nullable) NSArray<JHMapRegion *> *regions;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSNumber *> *valuesByRegion;
@property (nonatomic, assign) JHMapChartProjection projection;

/// 可选的两个色阶端点。省略时由有效区域数据确定范围。
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *colorDomain;
@property (nonatomic, strong) UIColor *minimumColor;
@property (nonatomic, strong) UIColor *maximumColor;
@property (nonatomic, strong) UIColor *missingColor;
@property (nonatomic, strong) UIColor *borderColor;
@property (nonatomic, assign) BOOL showsLabels;
@property (nonatomic, assign) BOOL showsLegend;
@property (nonatomic, weak, nullable) id<JHMapChartDelegate> delegate;

/// 以图表视图坐标查询区域。地图空白、湖泊等多边形孔洞返回 nil。
- (nullable JHMapRegion *)regionAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
