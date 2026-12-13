/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import <AppKit/AppKit.h>

@class SolGame;
@class SolTableView;

@protocol SolTableDelegate <NSObject>
- (void)tableDidAct:(SolTableView *)table;      /* the player changed the game */
- (void)tableDidChange:(SolTableView *)table;   /* anything changed: refresh status */
- (void)tableDidWin:(SolTableView *)table;
@end

@interface SolTableView : NSView

@property (nonatomic, strong) SolGame *game;
@property (nonatomic, weak) id<SolTableDelegate> delegate;
@property (nonatomic) BOOL dark;
@property (nonatomic) BOOL fourColour;
@property (nonatomic) int backStyle;
@property (nonatomic) BOOL autoSafe;
@property (nonatomic) BOOL autoFinish;

- (void)showHint;
- (void)undo;
- (void)redo;
- (void)drawFromStock;

@end
