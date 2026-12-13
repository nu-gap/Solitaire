/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 Joseph Maloney
 */

#import <Foundation/Foundation.h>

/* Piles: stock, waste, four foundations, seven tableau columns. */
enum {
  SolStock = 0,
  SolWaste = 1,
  SolFound0 = 2,
  SolTab0 = 6,
  SolPileCount = 13
};

#define SolFaceUp 0x80

typedef struct {
  int n;
  unsigned char c[52];   /* card id 0..51, | SolFaceUp when face up */
} SolPile;

typedef struct {
  SolPile p[SolPileCount];
  int score;
  int moves;
  int recycles;
} SolState;

/* Suits: 0 spades, 1 hearts, 2 diamonds, 3 clubs. Ranks 1..13. */
static inline int SolCardId(int c) { return c & 0x3f; }
static inline int SolSuit(int c) { return (c & 0x3f) / 13; }
static inline int SolRank(int c) { return (c & 0x3f) % 13 + 1; }
static inline BOOL SolIsUp(int c) { return (c & SolFaceUp) != 0; }
static inline BOOL SolIsRed(int c) { int s = SolSuit(c); return s == 1 || s == 2; }
static inline BOOL SolIsFound(int p) { return p >= SolFound0 && p < SolTab0; }
static inline BOOL SolIsTab(int p) { return p >= SolTab0 && p < SolPileCount; }

@interface SolGame : NSObject

@property (nonatomic, readonly) unsigned deal;
@property (nonatomic, readonly) int drawCount;
@property (nonatomic, readonly) BOOL scoring;

- (instancetype)initWithDeal:(unsigned)deal drawCount:(int)draw scoring:(BOOL)scoring;
- (instancetype)initWithArchive:(NSDictionary *)archive;
- (NSDictionary *)archive;

- (SolState *)state;

/* Rules */
- (BOOL)canMoveFrom:(int)src index:(int)idx to:(int)dst;
- (int)foundationForPile:(int)src;   /* -1 if the top card cannot go up */

/* User actions: each records one undo step and counts as a move. */
- (BOOL)moveFrom:(int)src index:(int)idx to:(int)dst;
- (BOOL)sendToFoundation:(int)src;
- (BOOL)drawFromStock;

/* Automatic moves: no undo step, no move count. */
- (BOOL)performSafeMove;
- (BOOL)canAutoFinish;
- (BOOL)performFinishStep;

- (BOOL)isWon;
- (BOOL)hasStarted;

/* Hint: source pile and card index; dst is -1 for "draw from the stock". */
- (BOOL)findHintSource:(int *)src index:(int *)idx target:(int *)dst;

- (BOOL)canUndo;
- (BOOL)canRedo;
- (void)undo;
- (void)redo;

@end
