#import <Foundation/Foundation.h>

/// Least-squares coefficients and Pearson correlation over complete finite pairs.
typedef struct { double slope, intercept, correlation; } JHLinearFit;

/// Scale both dimensions before computing centered sums so large finite samples do not overflow.
static inline JHLinearFit JHFitPairs(NSUInteger count, BOOL (^readPair)(NSUInteger, double *, double *)) {
    double unitX = 0, unitY = 0;
    NSUInteger n = 0;
    for (NSUInteger i = 0; i < count; i++) {
        double x, y;
        if (!readPair(i, &x, &y) || !isfinite(x) || !isfinite(y)) continue;
        unitX = MAX(unitX, fabs(x));
        unitY = MAX(unitY, fabs(y));
        n++;
    }
    JHLinearFit invalid = {NAN,NAN,NAN};
    if (n < 2 || unitX == 0) return invalid;
    if (!unitY) unitY = 1;
    double mx = 0, my = 0, xx = 0, yy = 0, xy = 0;
    NSUInteger used = 0;
    for (NSUInteger i = 0; i < count; i++) {
        double x, y;
        if (!readPair(i, &x, &y) || !isfinite(x) || !isfinite(y)) continue;
        x /= unitX;
        y /= unitY;
        double dx = x-mx, dy = y-my;
        used++;
        mx += dx / used;
        my += dy / used;
        xx += dx * (x-mx);
        yy += dy * (y-my);
        xy += dx * (y-my);
    }
    if (!(xx > 0)) return invalid;
    double correlation = yy > 0 ? fmax(-1, fmin(1, xy / sqrt(xx) / sqrt(yy))) : NAN;
    if (xy == 0) return (JHLinearFit){0, my * unitY, correlation};
    double slope = xy/xx;
    return (JHLinearFit){slope * (unitY/unitX), (my-slope*mx) * unitY, correlation};
}
