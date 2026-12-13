/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import <AppKit/AppKit.h>

/* Statistics are kept in NSUserDefaults, one dictionary per draw mode. */
@interface SolStats : NSObject
+ (NSDictionary *)statsForDraw:(int)draw;
+ (void)recordStartForDraw:(int)draw;
+ (void)recordAbandonForDraw:(int)draw;
+ (void)recordWinForDraw:(int)draw deal:(unsigned)deal seconds:(int)secs
                   moves:(int)moves score:(int)score scoring:(BOOL)scoring;
+ (void)resetDraw:(int)draw;
@end

@interface SolStatsPanel : NSObject
- (void)showForDraw:(int)draw;
@end

@protocol SolOptionsDelegate <NSObject>
- (void)optionsDidChange;
@end

@interface SolOptionsPanel : NSObject
@property (nonatomic, weak) id<SolOptionsDelegate> delegate;
- (void)show;
@end

/* Asks for a deal number; returns 0 when cancelled. */
unsigned SolRunChooseDeal(unsigned current);

NSString *SolFormatTime(int secs);
