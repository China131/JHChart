//
//  JHColumnItem.m
//  JHChartDemo
//
//  Created by Jian Hao on 2017/7/3.
//  Copyright © 2017 JH. All rights reserved.
//

#import "JHColumnItem.h"
#import "JHIndexPath.h"
@interface JHColumnItem ()

@property(nonatomic,strong)NSArray *valueArray;

@property (nonatomic , strong)id colors;

@property (nonatomic , assign)CGFloat perHeight;

@end

@implementation JHColumnItem

-(instancetype)initWithFrame:(CGRect)frame perHeight:(CGFloat)perHeight valueArray:(id)values colors:(id)colors{
    if (self = [super initWithFrame:frame]) {
        if ([values isKindOfClass:[NSArray class]]) {
            _valueArray = values;
            _colors = colors;
            _perHeight = perHeight;
            [self configBaseView];
        }else{
            self.backgroundColor = colors;
            self.tag = 0 ;
            [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(itemsClick:)]];

        }
    }
    return self;
}


/// Stack segments on both sides of zero. Invert the value direction for UIKit’s downward Y axis.
- (instancetype)initWithSignedFrame:(CGRect)frame horizontal:(BOOL)horizontal zero:(CGFloat)zero
                              scale:(CGFloat)scale values:(id)values colors:(id)colors {
    if (![values isKindOfClass:NSArray.class]) {
        return [self initWithFrame:frame perHeight:0 valueArray:values colors:colors];
    }
    if ((self = [super initWithFrame:frame])) {
        CGFloat lower = zero, upper = zero;
        NSArray *segments = values;
        for (NSUInteger i = 0; i < segments.count; i++) {
            double amount = [segments[i] doubleValue];
            if (!isfinite(amount) || amount == 0) continue;
            CGFloat length = fabs(amount) * scale;
            BOOL backwards = horizontal ? amount < 0 : amount > 0;
            if (backwards) lower -= length;
            CGFloat start = backwards ? lower : upper;
            if (!backwards) upper += length;
            CGRect rect = horizontal ? CGRectMake(start, 0, length, CGRectGetHeight(frame))
                                     : CGRectMake(0, start, CGRectGetWidth(frame), length);
            UIView *segment = [[UIView alloc] initWithFrame:rect];
            segment.tag = i;
            segment.backgroundColor = [colors isKindOfClass:NSArray.class]
                ? (i < [colors count] ? colors[i] : UIColor.greenColor) : colors;
            [segment addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(itemsClick:)]];
            [self addSubview:segment];
        }
    }
    return self;
}

/// Accumulate segment heights from the column base so adjacent fills share an edge.
- (void)configBaseView{
    CGFloat bottom = CGRectGetHeight(self.bounds);
    for (NSUInteger i = 0; i < _valueArray.count; i++) {
        UIView *item = [[UIView alloc] init];
        CGFloat height = [_valueArray[i] doubleValue] * _perHeight;
        item.translatesAutoresizingMaskIntoConstraints = NO;
        [item addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(itemsClick:)]];
        item.tag = i;
        bottom -= height;
        item.frame = CGRectMake(0, bottom, CGRectGetWidth(self.bounds), height);
        if ([_colors isKindOfClass:NSArray.class]) {
            item.backgroundColor = i < [_colors count] ? _colors[i] : UIColor.greenColor;
        } else {
            item.backgroundColor = _colors;
        }
        [self addSubview:item];
    }
}

- (void)itemsClick:(UITapGestureRecognizer *)sender{
    if (_delegate) {
        if ([_delegate respondsToSelector:@selector(columnItem:didClickAtIndexPath:)]) {
            JHIndexPath *index = [JHIndexPath indexPathWithSection:self.indexPath.section row:self.indexPath.row index:sender.view.tag];
            [_delegate columnItem:self didClickAtIndexPath:index];
        }
    }
}
@end
