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

/// Read WGS84 Polygon and MultiPolygon FeatureCollections. Pass nil to use feature.id.
/// Region identifiers must be unique. Split polygons that cross the antimeridian in the GeoJSON.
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

/// Optional color-scale endpoints. When omitted, use the range of valid region data.
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *colorDomain;
@property (nonatomic, strong) UIColor *minimumColor;
@property (nonatomic, strong) UIColor *maximumColor;
@property (nonatomic, strong) UIColor *missingColor;
@property (nonatomic, strong) UIColor *borderColor;
@property (nonatomic, assign) BOOL showsLabels;
@property (nonatomic, assign) BOOL showsLegend;
@property (nonatomic, weak, nullable) id<JHMapChartDelegate> delegate;

/// Find a region in chart view coordinates. Return nil for empty map areas and polygon holes such as lakes.
- (nullable JHMapRegion *)regionAtPoint:(CGPoint)point;

@end

NS_ASSUME_NONNULL_END
