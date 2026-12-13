/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import <AppKit/AppKit.h>

/* Vector drawing for the cards, backs, slots and table. Every routine
   expects a flipped view (origin top left). */

typedef enum {
  SolSlotPlain = 0,
  SolSlotFoundation,
  SolSlotStock,
  SolSlotKing
} SolSlotKind;

NSColor *SolHex(unsigned rgb, CGFloat alpha);

@interface SolCardArt : NSObject

+ (void)drawFeltInRect:(NSRect)rect dark:(BOOL)dark;
+ (void)drawSlotInRect:(NSRect)rect kind:(SolSlotKind)kind dark:(BOOL)dark;
+ (void)drawFaceOfCard:(int)card inRect:(NSRect)rect fourColour:(BOOL)four;
+ (void)drawBackInRect:(NSRect)rect style:(int)style;
+ (void)drawShadowForRect:(NSRect)rect lifted:(BOOL)lifted;
+ (void)drawOutline:(NSRect)rect colour:(NSColor *)colour width:(CGFloat)width glow:(BOOL)glow;
+ (void)drawSuit:(int)suit inRect:(NSRect)rect colour:(NSColor *)colour;
+ (CGFloat)cornerRadiusForWidth:(CGFloat)width;

@end
